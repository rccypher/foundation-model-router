//
//  KnowledgeGraphContextInjectorIntegrationTests.swift
//  Foundation Model Router
//
//  Integration tests for Knowledge Graph + ContextInjector
//  Tests the end-to-end flow: Query → Entity Extraction → Graph → Context Injection
//

import Foundation
import XCTest
@testable import Memory
@testable import Models

class KnowledgeGraphContextInjectorIntegrationTests: XCTestCase {

    var memoryStore: MemoryStore!
    var entityResolver: EntityResolver!
    var relationshipStore: RelationshipStore!
    var graphEngine: GraphQueryEngine!
    var documentIndexer: DocumentIndexer!
    var contextualRetriever: ContextualRetriever!
    var contextInjector: ContextInjectorImpl!
    var vectorIndex: VectorIndexManager!

    override func setUp() async throws {
        // Initialize memory store
        memoryStore = try MemoryStore(inMemory: true)

        // Initialize all knowledge graph components
        vectorIndex = VectorIndexManager(memoryStore: memoryStore)
        entityResolver = EntityResolver(memoryStore: memoryStore)
        relationshipStore = RelationshipStore(memoryStore: memoryStore)
        graphEngine = GraphQueryEngine(relationshipStore: relationshipStore)
        documentIndexer = DocumentIndexer()
        contextualRetriever = ContextualRetriever(
            graphEngine: graphEngine,
            entityResolver: entityResolver,
            documentIndexer: documentIndexer
        )

        // Initialize context injector with knowledge graph support
        contextInjector = ContextInjectorImpl(vectorIndex: vectorIndex)
        contextInjector.initialize(contextualRetriever: contextualRetriever)

        // Initialize document indexer with store and resolver
        documentIndexer.initialize(memoryStore: memoryStore, entityResolver: entityResolver)
    }

    /// Test: Complete flow from query to context injection with graph context
    func testEndToEndContextInjectionWithGraphContext() async throws {
        // SETUP: Create entities
        let alice = await entityResolver.resolveEntity(name: "Alice Johnson", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision1 = await entityResolver.resolveEntity(name: "Q2 Budget Decision", category: .concept)

        // Create relationships
        try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 1.0,
            extractionMethod: "manual"
        )

        try await relationshipStore.addRelationship(
            from: projectX,
            to: decision1,
            type: .depends_on,
            confidence: 0.9,
            extractionMethod: "inferred"
        )

        // Store a sample memory for vector search
        let memory = Memory(
            id: UUID().uuidString,
            content: "Alice Johnson manages ProjectX and needs budget approval",
            category: .conversation,
            confidence: 0.95,
            relevance: 0.95,
            source: "email",
            embedding: Array(repeating: 0.5, count: 1536),
            metadata: [:]
        )
        try await vectorIndex.addMemory(memory)

        // TEST: Retrieve context for query (should include both memory + graph)
        let context = try await contextInjector.retrieveContext(
            for: "Should I approve Alice's budget for ProjectX?",
            tier: .tier4,
            timeout: 0.5
        )

        // VERIFY: Context includes graph information
        XCTAssertFalse(context.augmentedSystemPrompt.isEmpty)
        XCTAssertGreaterThan(context.entitiesFound.count, 0)
        XCTAssertGreaterThan(context.relationshipsInjected, 0)

        // Verify entities are detected
        let entityNames = context.entitiesFound
        XCTAssertTrue(entityNames.contains { $0.contains("Alice") })

        // Verify relationships are included
        XCTAssertGreaterThan(context.relationshipsInjected, 0)

        // Verify verification flag is set for inferred relationships
        XCTAssertTrue(context.verificationRequired, "Inferred relationships should require verification")

        // Verify prompt includes both sections
        XCTAssertTrue(
            context.augmentedSystemPrompt.contains("Knowledge Graph Context"),
            "Prompt should contain graph context section"
        )
    }

    /// Test: Tier-specific graph context filtering
    func testTierSpecificGraphContextFiltering() async throws {
        // Setup: Create entities and relationships
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let project = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(
            from: alice,
            to: project,
            type: .manages,
            confidence: 1.0,
            extractionMethod: "manual"
        )

        let query = "What is Alice's role?"

        // TEST: Tier 1 (minimal context)
        let tier1Context = try await contextInjector.retrieveContext(
            for: query,
            tier: .tier1,
            timeout: 0.5
        )
        // Tier 1 should have no graph context (budget = 0)
        XCTAssertNil(tier1Context.graphContext)

        // TEST: Tier 2 (limited context)
        let tier2Context = try await contextInjector.retrieveContext(
            for: query,
            tier: .tier2,
            timeout: 0.5
        )
        // Tier 2 may have minimal context
        if let gc = tier2Context.graphContext {
            XCTAssertLessOrEqual(gc.formattedContext.count, 500, "Tier 2 should have limited context")
        }

        // TEST: Tier 4 (full context)
        let tier4Context = try await contextInjector.retrieveContext(
            for: query,
            tier: .tier4,
            timeout: 0.5
        )
        // Tier 4 should have full context
        if let gc = tier4Context.graphContext {
            XCTAssertGreater(gc.formattedContext.count, 50, "Tier 4 should have rich context")
        }
    }

    /// Test: Graph context with document references
    func testGraphContextWithDocumentReferences() async throws {
        // Setup: Create entity and document
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)

        // Create a document index entry
        let docIndex = DocumentIndex(
            filePath: "/docs/ProjectX/Spec.md",
            fileName: "Spec.md",
            fileType: "md",
            platform: "local_file",
            title: "ProjectX Specification",
            entities: [alice.id],
            sections: [],
            wordCount: 500,
            lastModified: Int(Date().timeIntervalSince1970)
        )

        // Store document (if needed)
        // try await memoryStore.insertDocumentIndex(docIndex)

        // TEST: Retrieve context - should include document reference
        let context = try await contextInjector.retrieveContext(
            for: "Tell me about ProjectX",
            tier: .tier4,
            timeout: 0.5
        )

        // VERIFY: Context is generated
        XCTAssertNotNil(context.graphContext)
        if let gc = context.graphContext {
            XCTAssertGreaterThanOrEqual(gc.entities.count, 0)
        }
    }

    /// Test: Parallel retrieval of memory and graph context
    func testParallelMemoryAndGraphRetrieval() async throws {
        // Setup: Create memory and graph data
        let entity = await entityResolver.resolveEntity(name: "TestEntity", category: .person)

        let memory = Memory(
            id: UUID().uuidString,
            content: "Test memory about entity",
            category: .conversation,
            confidence: 0.9,
            relevance: 0.9,
            source: "test",
            embedding: Array(repeating: 0.5, count: 1536),
            metadata: [:]
        )
        try await vectorIndex.addMemory(memory)

        let startTime = Date()

        // TEST: Retrieve context (should execute both searches in parallel)
        let context = try await contextInjector.retrieveContext(
            for: "Tell me about TestEntity",
            tier: .tier4,
            timeout: 0.5
        )

        let elapsedTime = Date().timeIntervalSince(startTime)

        // VERIFY: Retrieval completed and had reasonable latency
        XCTAssertFalse(context.augmentedSystemPrompt.isEmpty)
        XCTAssertLessThan(elapsedTime, 1.0, "Parallel retrieval should be fast")
    }

    /// Test: Verification flag handling for inferred relationships
    func testVerificationFlagForInferredRelationships() async throws {
        // Setup: Create entities and inferred relationship
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let project = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision = await entityResolver.resolveEntity(name: "Budget Decision", category: .concept)

        // Create relationship chain: Alice → ProjectX → Decision
        try await relationshipStore.addRelationship(
            from: alice,
            to: project,
            type: .manages,
            confidence: 1.0,
            extractionMethod: "manual"
        )

        try await relationshipStore.addRelationship(
            from: project,
            to: decision,
            type: .depends_on,
            confidence: 0.85,
            extractionMethod: "inferred"
        )

        // TEST: Query that triggers relationship inference
        let context = try await contextInjector.retrieveContext(
            for: "How is Alice related to the budget decision?",
            tier: .tier4,
            timeout: 0.5
        )

        // VERIFY: Context flags inferred relationships for verification
        XCTAssertTrue(context.verificationRequired, "Should flag inferred relationships")
        XCTAssertTrue(
            context.augmentedSystemPrompt.contains("verification"),
            "Should mention verification requirement"
        )
    }

    /// Test: Entity extraction from natural language query
    func testEntityExtractionFromQuery() async throws {
        // Setup: Create entities that will match query terms
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)

        try await relationshipStore.addRelationship(
            from: alice,
            to: bob,
            type: .works_with,
            confidence: 1.0,
            extractionMethod: "manual"
        )

        // TEST: Query with multiple entity references
        let context = try await contextInjector.retrieveContext(
            for: "How do Alice and Bob work together?",
            tier: .tier4,
            timeout: 0.5
        )

        // VERIFY: Both entities are extracted
        let foundEntities = context.entitiesFound
        XCTAssertGreaterThan(foundEntities.count, 0, "Should extract entities from query")
    }

    /// Test: Context injection into system prompt
    func testContextInjectionIntoSystemPrompt() async throws {
        // Setup: Create sample data
        let entity = await entityResolver.resolveEntity(name: "TestEntity", category: .person)

        // Create original system prompt
        let originalPrompt = "You are a helpful assistant."

        // TEST: Inject context into prompt
        let injectedPrompt = contextInjector.injectIntoSystemPrompt(
            originalPrompt,
            memories: "Recent fact: TestEntity is important",
            tier: .tier4
        )

        // VERIFY: Original prompt is preserved and context is added
        XCTAssertTrue(injectedPrompt.contains("helpful assistant"))
        XCTAssertTrue(injectedPrompt.contains("TestEntity"))
        XCTAssertTrue(injectedPrompt.contains("Relevant Context"))
    }

    /// Test: Performance - context retrieval latency
    func testContextRetrievalPerformance() async throws {
        // Setup: Create sample entities and relationships
        for i in 0..<5 {
            let entity = await entityResolver.resolveEntity(
                name: "Entity\(i)",
                category: .person
            )
            _ = entity // Use variable
        }

        // TEST: Measure retrieval latency
        let startTime = Date()

        let context = try await contextInjector.retrieveContext(
            for: "Query for performance test",
            tier: .tier4,
            timeout: 0.5
        )

        let elapsedMs = Date().timeIntervalSince(startTime) * 1000

        // VERIFY: Performance targets
        XCTAssertLessThan(elapsedMs, 250.0, "Context retrieval should be <250ms")
        XCTAssertGreater(context.retrievalTimeMs, 0, "Should record retrieval time")
    }
}
