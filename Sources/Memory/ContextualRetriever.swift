//
//  ContextualRetriever.swift
//  Foundation Model Router
//
//  Query-based context retrieval from knowledge graph.
//  Global Actor coordinates entity extraction and subgraph assembly.
//  Implements Knowledge Graph Phase 5.
//

import Foundation

// MARK: - Global Actor for Contextual Retrieval

@globalActor
public actor ContextualRetriever {
    public static let shared = ContextualRetriever()

    // MARK: - Properties

    private weak var graphEngine: GraphQueryEngine?
    private weak var entityResolver: EntityResolver?
    private weak var documentIndexer: DocumentIndexer?
    private weak var relationshipStore: RelationshipStore?

    // MARK: - Initialization

    public init() {}

    public func initialize(
        graphEngine: GraphQueryEngine,
        entityResolver: EntityResolver,
        documentIndexer: DocumentIndexer,
        relationshipStore: RelationshipStore
    ) {
        self.graphEngine = graphEngine
        self.entityResolver = entityResolver
        self.documentIndexer = documentIndexer
        self.relationshipStore = relationshipStore
    }

    // MARK: - Main Query Method

    /// Get rich context for a user query
    public func getContextForQuery(
        query: String,
        tier: String = "hot",
        requiresVerification: Bool = true
    ) async throws -> GraphContext {
        var context = GraphContext(query: query, tier: tier)

        // Extract entities from query
        let queryEntities = try await extractEntitiesFromQuery(query)
        context.entities = queryEntities

        // For each entity, get subgraph
        var allRelationships: [Relationship] = []
        var allConnectedEntities: [Entity] = []
        var allDocuments: [DocumentIndex] = []

        for entity in queryEntities {
            // Get subgraph around entity
            if let subgraph = try await graphEngine?.getSubgraph(around: entity, maxDepth: 2) {
                context.circuitBreakerTriggered = context.circuitBreakerTriggered || subgraph.circuitBreakerTriggered

                // Add entities from subgraph
                for node in subgraph.nodes {
                    if let resolvedEntity = await entityResolver?.getEntity(id: node.id) {
                        allConnectedEntities.append(resolvedEntity)
                    }
                }

                // Add relationships from subgraph
                for edge in subgraph.edges {
                    // Reconstruct relationship from edge
                    let rel = Relationship(
                        id: edge.id,
                        fromEntityId: edge.fromEntityId,
                        toEntityId: edge.toEntityId,
                        relationType: RelationType(rawValue: edge.relationType) ?? .related_to,
                        confidence: edge.confidence,
                        extractionMethod: edge.extractionMethod,
                        tier: edge.tier
                    )
                    allRelationships.append(rel)
                }
            }

            // Find documents mentioning this entity
            let docs = try await findDocumentsForEntity(entity)
            allDocuments.append(contentsOf: docs)
        }

        // Organize relationships by verification status
        context.relationships = allRelationships
        context.verifiedRelationships = allRelationships.filter { $0.isUserDefined }
        context.inferredRelationships = allRelationships.filter { $0.isInferred }
        context.documents = allDocuments
        context.connectedEntities = allConnectedEntities

        // Determine if verification is needed
        context.verificationRequired = requiresVerification && context.inferredRelationships.count > 0

        // Format context for injection
        context.formattedContext = try formatContextForLLM(
            query: query,
            entities: queryEntities,
            relationships: context.relationships,
            documents: allDocuments,
            verificationRequired: context.verificationRequired
        )

        return context
    }

    // MARK: - Entity Extraction from Query

    private func extractEntitiesFromQuery(_ query: String) async throws -> [Entity] {
        guard let resolver = entityResolver else { return [] }

        var entities: [Entity] = []
        var seenIds = Set<String>()

        // Simple extraction: capital letter sequences
        let pattern = "(?:[A-Z][a-z]+\\s)+|[A-Z0-9]{2,}"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(query.startIndex..., in: query)
            let matches = regex.matches(in: query, range: range)

            for match in matches {
                if let stringRange = Range(match.range, in: query) {
                    let candidate = String(query[stringRange]).trimmingCharacters(in: .whitespaces)

                    if candidate.count >= 2 && candidate.count <= 50 {
                        // Try to infer category from context
                        var category = EntityCategory.concept
                        if query.contains("who") || query.contains("person") || query.contains("manager") {
                            category = .person
                        } else if query.contains("project") || query.contains("work") {
                            category = .project
                        }

                        let entity = await resolver.resolveEntity(name: candidate, category: category)
                        if !seenIds.contains(entity.id) {
                            entities.append(entity)
                            seenIds.insert(entity.id)
                        }
                    }
                }
            }
        }

        return entities
    }

    // MARK: - Document Discovery

    private func findDocumentsForEntity(_ entity: Entity) async throws -> [DocumentIndex] {
        guard let indexer = documentIndexer else { return [] }

        // Get all indexed documents
        let allDocs = try await getAllIndexedDocuments()

        // Filter documents that mention this entity
        return allDocs.filter { doc in
            doc.entities.contains(entity.id)
        }
    }

    private func getAllIndexedDocuments() async throws -> [DocumentIndex] {
        // Placeholder: would retrieve from MemoryStore
        return []
    }

    // MARK: - Context Formatting

    private func formatContextForLLM(
        query: String,
        entities: [Entity],
        relationships: [Relationship],
        documents: [DocumentIndex],
        verificationRequired: Bool
    ) throws -> String {
        var formatted = "## Knowledge Graph Context\n\n"

        formatted += "**Query:** \(query)\n\n"

        if verificationRequired {
            formatted += "⚠️ **VERIFICATION REQUIRED:** Some relationships below are AI-inferred and need review.\n\n"
        }

        // Entities
        if !entities.isEmpty {
            formatted += "### Entities (\(entities.count))\n"
            for entity in entities {
                formatted += "- **\(entity.canonicalName)** (\(entity.category.rawValue))\n"
                if !entity.attributes.isEmpty {
                    for (key, value) in entity.attributes {
                        formatted += "  - \(key): \(value)\n"
                    }
                }
            }
            formatted += "\n"
        }

        // Relationships
        if !relationships.isEmpty {
            formatted += "### Relationships (\(relationships.count))\n"
            for rel in relationships {
                let verified = rel.isVerified ? "✅" : "⚠️"
                let confidence = String(format: "%.0f%%", rel.confidence * 100)
                formatted += "- \(verified) Related: \(rel.relationType.rawValue) [\(confidence)]\n"
            }
            formatted += "\n"
        }

        // Documents
        if !documents.isEmpty {
            formatted += "### Referenced Documents (\(documents.count))\n"
            for doc in documents {
                formatted += "- **\(doc.title)** (\(doc.fileType), \(doc.wordCount) words)\n"
                formatted += "  Path: \(doc.filePath)\n"
            }
            formatted += "\n"
        }

        return formatted
    }
}

// MARK: - Graph Context

/// Rich context for LLM including entities, relationships, and documents
public struct GraphContext: Sendable {
    public var query: String
    public var tier: String // "hot" or "cold"
    public var entities: [Entity]
    public var connectedEntities: [Entity]
    public var relationships: [Relationship]
    public var verifiedRelationships: [Relationship]
    public var inferredRelationships: [Relationship]
    public var documents: [DocumentIndex]
    public var formattedContext: String
    public var verificationRequired: Bool
    public var circuitBreakerTriggered: Bool

    public init(
        query: String,
        tier: String = "hot",
        entities: [Entity] = [],
        connectedEntities: [Entity] = [],
        relationships: [Relationship] = [],
        verifiedRelationships: [Relationship] = [],
        inferredRelationships: [Relationship] = [],
        documents: [DocumentIndex] = [],
        formattedContext: String = "",
        verificationRequired: Bool = false,
        circuitBreakerTriggered: Bool = false
    ) {
        self.query = query
        self.tier = tier
        self.entities = entities
        self.connectedEntities = connectedEntities
        self.relationships = relationships
        self.verifiedRelationships = verifiedRelationships
        self.inferredRelationships = inferredRelationships
        self.documents = documents
        self.formattedContext = formattedContext
        self.verificationRequired = verificationRequired
        self.circuitBreakerTriggered = circuitBreakerTriggered
    }

    // MARK: - Computed Properties

    /// Whether context contains any inferred relationships
    public var hasInferredRelationships: Bool {
        return !inferredRelationships.isEmpty
    }

    /// Number of entities in context
    public var entityCount: Int {
        return entities.count + connectedEntities.count
    }

    /// Total relationship count
    public var relationshipCount: Int {
        return relationships.count
    }
}
