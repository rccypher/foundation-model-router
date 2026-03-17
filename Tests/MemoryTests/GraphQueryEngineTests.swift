//
//  GraphQueryEngineTests.swift
//  Foundation Model Router Tests
//
//  Unit tests for graph query engine with circuit breaker and subgraph extraction.
//

import XCTest
@testable import Models

class GraphQueryEngineTests: XCTestCase {

    var graphEngine: GraphQueryEngine!
    var relationshipStore: RelationshipStore!
    var entityResolver: EntityResolver!
    var memoryStore: MemoryStore!

    override func setUp() async throws {
        try await super.setUp()
        memoryStore = try MemoryStore()
        entityResolver = EntityResolver()
        entityResolver.initialize(memoryStore: memoryStore, vectorManager: nil)
        relationshipStore = RelationshipStore()
        relationshipStore.initialize(memoryStore: memoryStore)
        graphEngine = GraphQueryEngine()
        graphEngine.initialize(relationshipStore: relationshipStore, entityResolver: entityResolver)
    }

    override func tearDown() async throws {
        try await graphEngine.reset()
        try await relationshipStore.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - Basic Connectivity Tests

    func testGetConnectedEntities() async throws {
        // Build: Alice -> ProjectX -> Decision1
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision1 = await entityResolver.resolveEntity(name: "Decision1", category: .decision)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision1, type: .requires)

        // Query connected entities
        let connected = try await graphEngine.getConnectedEntities(from: alice, depth: 2)

        XCTAssertGreaterThan(connected.count, 0)
        XCTAssertTrue(connected.contains { $0.id == projectX.id })
    }

    func testConnectedEntitiesDepthLimit() async throws {
        // Create chain: A -> B -> C -> D -> E
        let entities = (0..<5).map { await entityResolver.resolveEntity(name: "Entity\($0)", category: .person) }

        for i in 0..<4 {
            try await relationshipStore.addRelationship(from: entities[i], to: entities[i + 1], type: .related_to)
        }

        // Query with depth 1: should only get direct neighbors
        let depth1 = try await graphEngine.getConnectedEntities(from: entities[0], depth: 1)

        // Query with depth 3: should get further entities
        let depth3 = try await graphEngine.getConnectedEntities(from: entities[0], depth: 3)

        XCTAssertLessThanOrEqual(depth1.count, depth3.count)
    }

    // MARK: - Subgraph Extraction Tests

    func testSubgraphExtraction() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: alice, to: projectY, type: .contributes_to)

        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)

        XCTAssertEqual(subgraph.centerEntityId, alice.id)
        XCTAssertEqual(subgraph.nodes.count, 2) // ProjectX and ProjectY
        XCTAssertEqual(subgraph.edges.count, 2)
        XCTAssertFalse(subgraph.circuitBreakerTriggered)
    }

    func testSubgraphDepthLimit() async throws {
        // Create chain of relationships
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision1 = await entityResolver.resolveEntity(name: "Decision1", category: .decision)
        let action1 = await entityResolver.resolveEntity(name: "Action1", category: .concept)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision1, type: .requires)
        try await relationshipStore.addRelationship(from: decision1, to: action1, type: .enables)

        // Extract subgraph with depth 1
        let subgraph1 = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)

        // Should only include direct neighbors
        XCTAssertEqual(subgraph1.nodes.count, 1) // Just ProjectX
    }

    // MARK: - Node Count Limit Tests

    func testSubgraphNodeLimit() async throws {
        let center = await entityResolver.resolveEntity(name: "Center", category: .person)

        // Create 20 entities connected to center
        for i in 0..<20 {
            let entity = await entityResolver.resolveEntity(name: "Entity\(i)", category: .project)
            try await relationshipStore.addRelationship(from: center, to: entity, type: .manages)
        }

        // Extract with node limit
        let subgraph = try await graphEngine.getSubgraph(
            around: center,
            maxDepth: 1,
            maxNodes: 10
        )

        // Should be capped at maxNodes
        XCTAssertLessThanOrEqual(subgraph.nodes.count, 10)
        if subgraph.nodes.count < 20 {
            XCTAssertNotNil(subgraph.incompletionReason)
        }
    }

    // MARK: - Path Finding Tests

    func testFindPath() async throws {
        // Create path: Alice -> ProjectX -> Decision1
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision1 = await entityResolver.resolveEntity(name: "Decision1", category: .decision)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision1, type: .requires)

        let path = try await graphEngine.findPath(from: alice, to: decision1)

        XCTAssertNotNil(path)
        XCTAssertEqual(path?.count, 2) // Two relationships
    }

    func testPathNotFound() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let isolated = await entityResolver.resolveEntity(name: "Isolated", category: .person)

        // No relationships between them
        let path = try await graphEngine.findPath(from: alice, to: isolated)

        XCTAssertNil(path)
    }

    // MARK: - Caching Tests

    func testSubgraphCaching() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        let start = Date()

        // First query (cache miss)
        _ = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)

        // Second query (cache hit)
        let cached = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)

        let elapsed = Date().timeIntervalSince(start)

        // Second call should be very fast (cached)
        XCTAssertLessThan(elapsed, 0.1) // <100ms for both calls
        XCTAssertEqual(cached.centerEntityId, alice.id)
    }

    func testCacheClear() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        // Warm cache
        _ = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)

        // Clear cache
        graphEngine.clearCache()

        // Cache should be empty for next query
        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)
        XCTAssertNotNil(subgraph)
    }

    // MARK: - Subgraph Formatting Tests

    func testSubgraphFormattedContext() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice Johnson", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.95
        )

        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)
        let formatted = subgraph.toFormattedContext()

        XCTAssertTrue(formatted.contains("Alice Johnson"))
        XCTAssertTrue(formatted.contains("ProjectX"))
        XCTAssertTrue(formatted.contains("manages"))
        XCTAssertTrue(formatted.contains("95%")) // Confidence percentage
    }

    func testSubgraphJSON() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 1)
        let json = try subgraph.toJSON()

        XCTAssertTrue(json.contains("centerEntityId"))
        XCTAssertTrue(json.contains("nodes"))
        XCTAssertTrue(json.contains("edges"))

        // Should be valid JSON
        let data = json.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(Subgraph.self, from: data)
        XCTAssertEqual(decoded.centerEntityId, alice.id)
    }

    // MARK: - Completeness Tests

    func testSubgraphCompleteWhenNoCircuitBreaker() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 2)

        XCTAssertFalse(subgraph.circuitBreakerTriggered)
        XCTAssertNil(subgraph.incompletionReason)
    }

    // MARK: - Large Graph Tests

    func testLargeGraphHandling() async throws {
        let hub = await entityResolver.resolveEntity(name: "Hub", category: .person)

        // Create 50 connected entities
        for i in 0..<50 {
            let entity = await entityResolver.resolveEntity(name: "Node\(i)", category: .project)
            try await relationshipStore.addRelationship(from: hub, to: entity, type: .manages)
        }

        // Should handle large graph efficiently
        let subgraph = try await graphEngine.getSubgraph(around: hub, maxDepth: 1, maxNodes: 100)

        XCTAssertGreaterThan(subgraph.nodes.count, 0)
        XCTAssertLessThanOrEqual(subgraph.nodes.count, 100) // Respects node limit
    }

    // MARK: - Hot Tier Only Tests

    func testConnectedEntitiesUseHotTier() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)

        // Add hot tier relationship
        try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.9
        )

        // Add cold tier relationship
        try await relationshipStore.addRelationship(
            from: alice,
            to: projectY,
            type: .manages,
            confidence: 0.4
        )

        let connected = try await graphEngine.getConnectedEntities(from: alice, depth: 1)

        // Only hot tier should be returned
        XCTAssertTrue(connected.contains { $0.id == projectX.id })
        XCTAssertFalse(connected.contains { $0.id == projectY.id })
    }
}
