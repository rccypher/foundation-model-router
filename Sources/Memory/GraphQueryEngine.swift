//
//  GraphQueryEngine.swift
//  Foundation Model Router
//
//  Graph traversal with circuit breaker pattern and subgraph caching.
//  Global Actor prevents contention with other stores.
//  Implements Knowledge Graph Phase 3.
//

import Foundation

// MARK: - LRU Cache for Subgraphs

private class SubgraphCache {
    private let maxSize: Int
    private var cache: [String: Subgraph] = [:]
    private var order: [String] = []

    init(maxSize: Int = 200) {
        self.maxSize = maxSize
    }

    func get(_ key: String) -> Subgraph? {
        guard let value = cache[key] else { return nil }
        // Move to end (most recently used)
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    func set(_ key: String, _ value: Subgraph) {
        // Remove if exists
        if cache[key] != nil {
            order.removeAll { $0 == key }
        }

        cache[key] = value
        order.append(key)

        // Evict oldest if over capacity
        if cache.count > maxSize {
            if let oldest = order.first {
                cache.removeValue(forKey: oldest)
                order.removeFirst()
            }
        }
    }

    func clear() {
        cache.removeAll()
        order.removeAll()
    }
}

// MARK: - Global Actor for Graph Queries

@globalActor
public actor GraphQueryEngine {
    public static let shared = GraphQueryEngine()

    // MARK: - Properties

    private weak var relationshipStore: RelationshipStore?
    private weak var entityResolver: EntityResolver?
    private let cache: SubgraphCache = SubgraphCache(maxSize: 200)

    // MARK: - Constants

    private static let MAX_DEPTH = 3
    private static let MAX_NODES = 100
    private static let MAX_EDGES = 200
    private static let CIRCUIT_BREAKER_THRESHOLD_MS = 150.0

    // MARK: - Initialization

    public init() {}

    /// Inject dependencies after creation
    public func initialize(relationshipStore: RelationshipStore, entityResolver: EntityResolver) {
        self.relationshipStore = relationshipStore
        self.entityResolver = entityResolver
    }

    // MARK: - Main Query Methods

    /// Get all entities connected to the given entity
    public func getConnectedEntities(from: Entity, depth: Int = 2) async throws -> [Entity] {
        let startTime = Date()

        // Clamp depth to max
        let actualDepth = min(depth, Self.MAX_DEPTH)

        // Check cache
        let cacheKey = "connected:\(from.id):depth=\(actualDepth)"
        if let cached = cache.get(cacheKey) {
            return cached.nodes.map { Entity(id: $0.id, canonicalName: $0.canonicalName, category: EntityCategory(rawValue: $0.category) ?? .person) }
        }

        var connected = Set<String>()
        try await traverseBFS(from: from, maxDepth: actualDepth, visited: &connected, startTime: startTime)

        // Convert to entities
        var entities: [Entity] = []
        for id in connected {
            if let entity = try await entityResolver?.getEntity(id: id) {
                entities.append(entity)
            }
        }

        return entities
    }

    /// Extract subgraph around an entity
    public func getSubgraph(
        around centerEntity: Entity,
        maxDepth: Int = 2,
        maxNodes: Int = 50
    ) async throws -> Subgraph {
        let startTime = Date()

        // Clamp depth
        let actualDepth = min(maxDepth, Self.MAX_DEPTH)

        // Check cache
        let cacheKey = "subgraph:\(centerEntity.id):depth=\(actualDepth):nodes=\(maxNodes)"
        if let cached = cache.get(cacheKey) {
            return cached
        }

        var subgraph = Subgraph(
            centerEntityId: centerEntity.id,
            maxDepth: actualDepth
        )

        // Track visited entities and edges to prevent cycles
        var visited = Set<String>([centerEntity.id])
        var edges = Set<String>()

        // BFS traversal with circuit breaker
        try await traverseSubgraph(
            from: centerEntity,
            depth: 0,
            maxDepth: actualDepth,
            maxNodes: maxNodes,
            visited: &visited,
            edges: &edges,
            subgraph: &subgraph,
            startTime: startTime
        )

        // Update subgraph metadata
        subgraph.depth = actualDepth

        // Cache result
        cache.set(cacheKey, subgraph)

        return subgraph
    }

    /// Find path between two entities
    public func findPath(from: Entity, to: Entity, maxDepth: Int = 3) async throws -> [Relationship]? {
        let startTime = Date()
        let actualDepth = min(maxDepth, Self.MAX_DEPTH)

        guard let relStore = relationshipStore else { return nil }

        // Simple BFS to find path
        var queue: [(entityId: String, path: [Relationship])] = [(from.id, [])]
        var visited = Set<String>([from.id])

        while !queue.isEmpty {
            // Check circuit breaker
            if Date().timeIntervalSince(startTime) > (Self.CIRCUIT_BREAKER_THRESHOLD_MS / 1000.0) {
                return nil // Timeout
            }

            let (currentId, currentPath) = queue.removeFirst()

            // Stop if we've reached max depth
            if currentPath.count >= actualDepth {
                continue
            }

            // Get relationships for current entity
            if let current = try await entityResolver?.getEntity(id: currentId) {
                let relationships = try await relStore.getRelationshipsDeepResearch(for: current)

                for rel in relationships {
                    if rel.toEntityId == to.id {
                        return currentPath + [rel]
                    }

                    if !visited.contains(rel.toEntityId) {
                        visited.insert(rel.toEntityId)
                        queue.append((rel.toEntityId, currentPath + [rel]))
                    }
                }
            }
        }

        return nil // No path found
    }

    // MARK: - Private Traversal Methods

    /// BFS traversal to collect connected entity IDs
    private func traverseBFS(
        from: Entity,
        maxDepth: Int,
        visited: inout Set<String>,
        startTime: Date
    ) async throws {
        guard let relStore = relationshipStore else { return }

        var queue: [(entityId: String, depth: Int)] = [(from.id, 0)]
        var localVisited = Set<String>([from.id])

        while !queue.isEmpty {
            // Circuit breaker: check elapsed time
            let elapsed = Date().timeIntervalSince(startTime) * 1000.0 // Convert to ms
            if elapsed > Self.CIRCUIT_BREAKER_THRESHOLD_MS {
                return // Time exceeded, stop traversal
            }

            let (currentId, currentDepth) = queue.removeFirst()

            // Stop if we've exceeded max depth
            if currentDepth >= maxDepth {
                continue
            }

            // Get relationships
            if let current = await entityResolver?.getEntity(id: currentId) {
                let relationships = try await relStore.getRelationships(for: current, tier: "hot")

                for rel in relationships {
                    visited.insert(rel.toEntityId)

                    if !localVisited.contains(rel.toEntityId) {
                        localVisited.insert(rel.toEntityId)
                        queue.append((rel.toEntityId, currentDepth + 1))
                    }
                }
            }
        }
    }

    /// DFS traversal for subgraph extraction with circuit breaker
    private func traverseSubgraph(
        from: Entity,
        depth: Int,
        maxDepth: Int,
        maxNodes: Int,
        visited: inout Set<String>,
        edges: inout Set<String>,
        subgraph: inout Subgraph,
        startTime: Date
    ) async throws {
        guard let relStore = relationshipStore else { return }

        // Circuit breaker: check elapsed time
        let elapsed = Date().timeIntervalSince(startTime) * 1000.0 // Convert to ms
        if elapsed > Self.CIRCUIT_BREAKER_THRESHOLD_MS {
            subgraph.circuitBreakerTriggered = true
            subgraph.incompletionReason = "Circuit breaker triggered: query exceeded \(Self.CIRCUIT_BREAKER_THRESHOLD_MS)ms threshold"
            return
        }

        // Stop if we've hit depth limit or node count limit
        if depth >= maxDepth || visited.count >= maxNodes {
            return
        }

        // Get relationships for current entity
        let relationships = try await relStore.getRelationshipsDeepResearch(for: from)

        for rel in relationships {
            // Skip if already visited
            if visited.contains(rel.toEntityId) {
                continue
            }

            // Check node limit
            if visited.count >= maxNodes {
                subgraph.incompletionReason = "Reached maximum node count (\(maxNodes))"
                return
            }

            // Check edge limit
            if edges.count >= Self.MAX_EDGES {
                subgraph.incompletionReason = "Reached maximum edge count (\(Self.MAX_EDGES))"
                return
            }

            // Mark as visited
            visited.insert(rel.toEntityId)

            // Add node
            if let toEntity = await entityResolver?.getEntity(id: rel.toEntityId) {
                let node = SubgraphNode(
                    id: toEntity.id,
                    canonicalName: toEntity.canonicalName,
                    category: toEntity.category.rawValue,
                    attributes: toEntity.attributes,
                    depth: depth + 1
                )
                subgraph.nodes.append(node)
            }

            // Add edge
            let edgeId = "\(rel.fromEntityId)-\(rel.relationType.rawValue)-\(rel.toEntityId)"
            if !edges.contains(edgeId) {
                edges.insert(edgeId)

                // Get the 'to' entity name
                var toName = rel.toEntityId
                if let toEntity = await entityResolver?.getEntity(id: rel.toEntityId) {
                    toName = toEntity.canonicalName
                }

                let edge = SubgraphEdge(
                    id: rel.id,
                    fromEntityId: rel.fromEntityId,
                    fromName: from.canonicalName,
                    toEntityId: rel.toEntityId,
                    toName: toName,
                    relationType: rel.relationType.rawValue,
                    confidence: rel.confidence,
                    tier: rel.tier,
                    extractionMethod: rel.extractionMethod
                )
                subgraph.edges.append(edge)
            }

            // Recursively traverse if not at max depth
            if depth + 1 < maxDepth {
                if let toEntity = await entityResolver?.getEntity(id: rel.toEntityId) {
                    try await traverseSubgraph(
                        from: toEntity,
                        depth: depth + 1,
                        maxDepth: maxDepth,
                        maxNodes: maxNodes,
                        visited: &visited,
                        edges: &edges,
                        subgraph: &subgraph,
                        startTime: startTime
                    )
                }
            }
        }
    }

    // MARK: - Cache Management

    /// Clear the subgraph cache
    public func clearCache() {
        cache.clear()
    }

    /// Reset the engine (for testing)
    public func reset() async {
        cache.clear()
    }
}

// MARK: - Errors

public enum GraphQueryError: Error {
    case noRelationshipStore
    case noEntityResolver
    case circuitBreakerTriggered
    case pathNotFound
}
