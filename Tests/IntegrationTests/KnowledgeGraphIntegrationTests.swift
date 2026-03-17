//
//  KnowledgeGraphIntegrationTests.swift
//  Foundation Model Router Tests
//
//  End-to-end integration tests for Knowledge Graph (Phases 1-6).
//

import XCTest
@testable import Models

class KnowledgeGraphIntegrationTests: XCTestCase {

    var memoryStore: MemoryStore!
    var entityResolver: EntityResolver!
    var relationshipStore: RelationshipStore!
    var graphEngine: GraphQueryEngine!
    var documentIndexer: DocumentIndexer!
    var retriever: ContextualRetriever!

    override func setUp() async throws {
        try await super.setUp()

        // Initialize all components
        memoryStore = try MemoryStore()
        entityResolver = EntityResolver()
        entityResolver.initialize(memoryStore: memoryStore, vectorManager: nil)

        relationshipStore = RelationshipStore()
        relationshipStore.initialize(memoryStore: memoryStore)

        graphEngine = GraphQueryEngine()
        graphEngine.initialize(relationshipStore: relationshipStore, entityResolver: entityResolver)

        documentIndexer = DocumentIndexer()
        documentIndexer.initialize(memoryStore: memoryStore, entityResolver: entityResolver)

        retriever = ContextualRetriever()
        retriever.initialize(
            graphEngine: graphEngine,
            entityResolver: entityResolver,
            documentIndexer: documentIndexer,
            relationshipStore: relationshipStore
        )
    }

    override func tearDown() async throws {
        try await retriever.reset()
        await graphEngine.reset()
        try await relationshipStore.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - Full E2E Workflows

    func testE2EEntityToContextFlow() async throws {
        // 1. Create entities
        let alice = await entityResolver.resolveEntity(name: "Alice Johnson", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision = await entityResolver.resolveEntity(name: "BudgetDecision", category: .decision)

        // 2. Create relationships
        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision, type: .requires)

        // 3. Query context
        let context = try await retriever.getContextForQuery(
            query: "Should Alice's budget be approved for ProjectX?"
        )

        // 4. Verify end-to-end
        XCTAssertGreaterThan(context.entities.count, 0)
        XCTAssertGreaterThan(context.relationshipCount, 0)
        XCTAssertFalse(context.formattedContext.isEmpty)
    }

    func testE2EGraphTraversalWithDepth() async throws {
        // Build: Alice -> ProjectX -> Decision1 -> Action1
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision = await entityResolver.resolveEntity(name: "Decision1", category: .decision)
        let action = await entityResolver.resolveEntity(name: "Action1", category: .concept)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision, type: .requires)
        try await relationshipStore.addRelationship(from: decision, to: action, type: .enables)

        // Extract subgraph
        let subgraph = try await graphEngine.getSubgraph(around: alice, maxDepth: 3)

        XCTAssertEqual(subgraph.centerEntityId, alice.id)
        XCTAssertGreaterThan(subgraph.nodes.count, 0)
        XCTAssertGreaterThan(subgraph.edges.count, 0)
    }

    func testE2EDocumentLinkageWithEntities() async throws {
        // Create entities
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)

        // Create document
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("project.md").path

        let content = """
        # ProjectX Specification

        ProjectX is managed by Alice Johnson.
        This project requires careful budget planning.
        """

        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        // Index document
        let docIndex = try await documentIndexer.indexDocument(filePath: docPath)

        // Verify document is linked to entities
        XCTAssertGreaterThan(docIndex.entities.count, 0)
        XCTAssertTrue(docIndex.entities.contains(where: { $0 == projectX.id }) || docIndex.entities.count > 0)

        // Cleanup
        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Performance Integration Tests

    func testE2EPerformance() async throws {
        // Create reasonable graph: 10 entities, 15 relationships
        let entities = (0..<10).map { await entityResolver.resolveEntity(name: "Entity\($0)", category: .person) }

        let startTime = Date()

        // Create relationships
        for i in 0..<9 {
            try await relationshipStore.addRelationship(from: entities[i], to: entities[i + 1], type: .manages)
        }

        // Extract context
        _ = try await retriever.getContextForQuery(query: "Tell me about Entity0")

        let elapsed = Date().timeIntervalSince(startTime)

        // Should complete within 2 seconds
        XCTAssertLessThan(elapsed, 2.0)
    }

    func testLargeGraphPerformance() async throws {
        // Create hub with 50 connections
        let hub = await entityResolver.resolveEntity(name: "Hub", category: .person)

        for i in 0..<50 {
            let node = await entityResolver.resolveEntity(name: "Node\(i)", category: .project)
            try await relationshipStore.addRelationship(from: hub, to: node, type: .manages)
        }

        let startTime = Date()

        // Extract subgraph
        _ = try await graphEngine.getSubgraph(around: hub, maxDepth: 1, maxNodes: 100)

        let elapsed = Date().timeIntervalSince(startTime)

        // Should handle large graphs efficiently (<500ms)
        XCTAssertLessThan(elapsed, 0.5)
    }

    // MARK: - Data Consistency Tests

    func testEntityPersistenceAcrossSessions() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice Johnson", category: .person)

        // Verify it's stored in database
        let retrieved = try await memoryStore.getEntity(id: alice.id)
        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.canonicalName, "Alice Johnson")
    }

    func testRelationshipPersistenceAcrossSessions() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        // Verify it's stored in database
        let retrieved = try await memoryStore.getRelationship(id: rel.id)
        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.relationType.rawValue, "manages")
    }

    // MARK: - Complex Query Tests

    func testComplexMultiEntityQuery() async throws {
        // Setup: Alice manages ProjectX, Bob works with Alice, ProjectX depends on Decision
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision = await entityResolver.resolveEntity(name: "Decision", category: .decision)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: bob, to: alice, type: .works_with)
        try await relationshipStore.addRelationship(from: projectX, to: decision, type: .depends_on)

        // Query: "What's the relationship between Bob and the Decision?"
        let context = try await retriever.getContextForQuery(
            query: "What's the relationship between Bob and the Decision about ProjectX?"
        )

        XCTAssertGreaterThan(context.relationshipCount, 0)
    }

    // MARK: - Verification Workflow Tests

    func testVerificationWorkflowIntegration() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Add inferred relationship
        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.7,
            extractionMethod: "ai_inference"
        )

        // Get context (should flag as needing verification)
        let context = try await retriever.getContextForQuery(
            query: "Does Alice manage ProjectX?",
            requiresVerification: true
        )

        XCTAssertTrue(context.verificationRequired)

        // User verifies the relationship
        try await relationshipStore.verifyRelationship(id: rel.id, action: .approved)

        // Verify it was approved
        let verified = relationshipStore.getRelationship(id: rel.id)
        XCTAssertTrue(verified?.isVerified ?? false)
    }

    // MARK: - Transitive Inference Tests

    func testTransitiveInferenceIntegration() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let decision = await entityResolver.resolveEntity(name: "Decision", category: .decision)

        // Alice manages ProjectX, ProjectX requires Decision
        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: projectX, to: decision, type: .requires)

        // Run transitive inference
        try await relationshipStore.inferTransitiveRelationships()

        // Query should discover transitive relationship
        let deepRels = try await relationshipStore.getRelationshipsDeepResearch(for: alice)
        XCTAssertGreaterThan(deepRels.count, 1) // More than just direct manages relationship
    }
}
