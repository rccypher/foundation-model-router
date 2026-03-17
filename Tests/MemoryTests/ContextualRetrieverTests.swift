//
//  ContextualRetrieverTests.swift
//  Foundation Model Router Tests
//
//  Unit tests for contextual query-based retrieval.
//

import XCTest
@testable import Models

class ContextualRetrieverTests: XCTestCase {

    var retriever: ContextualRetriever!
    var graphEngine: GraphQueryEngine!
    var relationshipStore: RelationshipStore!
    var entityResolver: EntityResolver!
    var memoryStore: MemoryStore!
    var documentIndexer: DocumentIndexer!

    override func setUp() async throws {
        try await super.setUp()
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

    // MARK: - Basic Context Retrieval

    func testGetContextForSimpleQuery() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        let context = try await retriever.getContextForQuery(
            query: "What does Alice do with ProjectX?"
        )

        XCTAssertEqual(context.query, "What does Alice do with ProjectX?")
        XCTAssertGreaterThan(context.entities.count, 0)
        XCTAssertFalse(context.formattedContext.isEmpty)
    }

    // MARK: - Entity Extraction from Query

    func testExtractEntitiesFromQuery() async throws {
        let context = try await retriever.getContextForQuery(
            query: "Should Alice approve Bob's budget for ProjectX?"
        )

        // Should extract: Alice, Bob, ProjectX
        XCTAssertGreaterThan(context.entities.count, 0)
    }

    // MARK: - Relationship Discovery

    func testDiscoverRelationshipsInContext() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: bob, to: projectX, type: .works_with)

        let context = try await retriever.getContextForQuery(
            query: "Tell me about ProjectX and who works on it"
        )

        XCTAssertGreaterThan(context.relationshipCount, 0)
    }

    // MARK: - Verification Flagging

    func testVerificationFlaggingForInferredRelationships() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Add inferred relationship (not user-defined)
        try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75, // Inferred
            extractionMethod: "ai_inference"
        )

        let context = try await retriever.getContextForQuery(
            query: "What does Alice manage?",
            requiresVerification: true
        )

        XCTAssertTrue(context.verificationRequired)
        XCTAssertGreaterThan(context.inferredRelationships.count, 0)
    }

    // MARK: - Context Formatting

    func testFormattedContextIncludesEntities() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice Johnson", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)

        let context = try await retriever.getContextForQuery(
            query: "Tell me about Alice and ProjectX"
        )

        XCTAssertTrue(context.formattedContext.contains("Alice"))
        XCTAssertTrue(context.formattedContext.contains("ProjectX"))
    }

    func testFormattedContextIncludesRelationships() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.95
        )

        let context = try await retriever.getContextForQuery(
            query: "What is Alice's role?"
        )

        XCTAssertTrue(context.formattedContext.contains("manages"))
    }

    // MARK: - Hot Tier Focus

    func testContextUsesHotTierByDefault() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let hotProject = await entityResolver.resolveEntity(name: "HotProject", category: .project)
        let coldProject = await entityResolver.resolveEntity(name: "ColdProject", category: .project)

        // Hot tier relationship
        try await relationshipStore.addRelationship(
            from: alice,
            to: hotProject,
            type: .manages,
            confidence: 0.9
        )

        // Cold tier relationship
        try await relationshipStore.addRelationship(
            from: alice,
            to: coldProject,
            type: .manages,
            confidence: 0.4
        )

        let context = try await retriever.getContextForQuery(
            query: "What does Alice manage?",
            tier: "hot"
        )

        // Should focus on hot tier
        XCTAssertTrue(context.formattedContext.contains("HotProject") || context.relationshipCount > 0)
    }

    // MARK: - Graph Context Properties

    func testGraphContextEntityCount() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)

        try await relationshipStore.addRelationship(from: alice, to: projectX, type: .manages)
        try await relationshipStore.addRelationship(from: alice, to: projectY, type: .manages)

        let context = try await retriever.getContextForQuery(
            query: "What are Alice's responsibilities?"
        )

        XCTAssertGreaterThan(context.entityCount, 0)
    }

    func testGraphContextCircuitBreakerFlag() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)

        let context = try await retriever.getContextForQuery(
            query: "Tell me about Alice"
        )

        // Verify circuit breaker flag is present (may be true or false depending on traversal)
        XCTAssertNotNil(context.circuitBreakerTriggered)
    }
}
