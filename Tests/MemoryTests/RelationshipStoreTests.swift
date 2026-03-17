//
//  RelationshipStoreTests.swift
//  Foundation Model Router Tests
//
//  Unit tests for relationship store with hot/cold tiering and verification.
//

import XCTest
@testable import Models

class RelationshipStoreTests: XCTestCase {

    var store: RelationshipStore!
    var memoryStore: MemoryStore!
    var resolver: EntityResolver!

    override func setUp() async throws {
        try await super.setUp()
        memoryStore = try MemoryStore()
        resolver = EntityResolver()
        resolver.initialize(memoryStore: memoryStore, vectorManager: nil)
        store = RelationshipStore()
        store.initialize(memoryStore: memoryStore)
    }

    override func tearDown() async throws {
        try await store.reset()
        try await resolver.reset()
        try await super.tearDown()
    }

    // MARK: - Basic Relationship CRUD Tests

    func testAddRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 1.0
        )

        XCTAssertEqual(rel.fromEntityId, alice.id)
        XCTAssertEqual(rel.toEntityId, projectX.id)
        XCTAssertEqual(rel.relationType, .manages)
        XCTAssertEqual(rel.confidence, 1.0)
        XCTAssertTrue(rel.isUserDefined)
    }

    func testGetRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let added = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages
        )

        let retrieved = store.getRelationship(id: added.id)

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.id, added.id)
    }

    // MARK: - Hot/Cold Tier Tests

    func testUserDefinedRelationshipHotTier() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 1.0, // User-defined
            extractionMethod: "user_defined"
        )

        XCTAssertTrue(rel.isHotTier)
        XCTAssertTrue(rel.isUserDefined)
    }

    func testHighConfidenceRelationshipHotTier() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.85, // >0.8 threshold
            extractionMethod: "ai_inference"
        )

        XCTAssertTrue(rel.isHotTier)
        XCTAssertTrue(rel.isHighConfidence)
    }

    func testLowConfidenceRelationshipColdTier() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.45, // <0.8 threshold
            extractionMethod: "inferred"
        )

        XCTAssertFalse(rel.isHotTier)
        XCTAssertEqual(rel.tier, "cold")
    }

    // MARK: - Query Tests

    func testQueryHotTierRelationships() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await resolver.resolveEntity(name: "ProjectY", category: .project)

        // Add hot tier relationship
        let hotRel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.9
        )

        // Add cold tier relationship
        let coldRel = try await store.addRelationship(
            from: alice,
            to: projectY,
            type: .manages,
            confidence: 0.4
        )

        // Query hot tier only
        let hotRelationships = try await store.getRelationships(
            for: alice,
            tier: "hot"
        )

        XCTAssertEqual(hotRelationships.count, 1)
        XCTAssertEqual(hotRelationships.first?.id, hotRel.id)
        XCTAssertFalse(hotRelationships.contains { $0.id == coldRel.id })
    }

    func testQueryByRelationType() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let bob = await resolver.resolveEntity(name: "Bob", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let manages = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages
        )

        let reports = try await store.addRelationship(
            from: alice,
            to: bob,
            type: .reports_to
        )

        // Query only manages relationships
        let managesRels = try await store.getRelationships(
            for: alice,
            type: .manages
        )

        XCTAssertEqual(managesRels.count, 1)
        XCTAssertEqual(managesRels.first?.id, manages.id)
        XCTAssertFalse(managesRels.contains { $0.id == reports.id })
    }

    func testDeepResearchQuery() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await resolver.resolveEntity(name: "ProjectY", category: .project)

        // Add hot and cold tier relationships
        let hotRel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.9
        )

        let coldRel = try await store.addRelationship(
            from: alice,
            to: projectY,
            type: .contributes_to,
            confidence: 0.4
        )

        // Deep research includes both tiers
        let deepResults = try await store.getRelationshipsDeepResearch(for: alice)

        XCTAssertEqual(deepResults.count, 2)
        XCTAssertTrue(deepResults.contains { $0.id == hotRel.id })
        XCTAssertTrue(deepResults.contains { $0.id == coldRel.id })
    }

    // MARK: - Verification Workflow Tests

    func testApproveRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75, // Unverified inference
            extractionMethod: "ai_inference"
        )

        let verification = try await store.verifyRelationship(
            id: rel.id,
            action: .approved,
            userId: "user@example.com"
        )

        XCTAssertEqual(verification.action, "approved")
        XCTAssertNotNil(verification.timestamp)

        // Verify relationship was updated
        let updated = store.getRelationship(id: rel.id)
        XCTAssertTrue(updated?.isVerified ?? false)
        XCTAssertEqual(updated?.verificationStatus, "approved")
    }

    func testRejectRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.6
        )

        try await store.verifyRelationship(
            id: rel.id,
            action: .rejected,
            userId: "user@example.com"
        )

        let updated = store.getRelationship(id: rel.id)
        XCTAssertEqual(updated?.verificationStatus, "rejected")
        XCTAssertEqual(updated?.tier, "cold") // Moved to cold tier
    }

    func testCorrectRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let originalConfidence = 0.6
        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: originalConfidence
        )

        try await store.verifyRelationship(
            id: rel.id,
            action: .corrected,
            userId: "user@example.com"
        )

        let updated = store.getRelationship(id: rel.id)
        // Confidence should increase by 0.1 (up to 1.0)
        XCTAssertGreaterThan(updated?.confidence ?? 0, originalConfidence)
        XCTAssertEqual(updated?.verificationStatus, "approved")
    }

    // MARK: - Transitive Inference Tests

    func testTransitiveInference() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)
        let decision1 = await resolver.resolveEntity(name: "Decision1", category: .decision)

        // Alice manages ProjectX
        let rel1 = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 1.0
        )

        // ProjectX requires Decision1
        let rel2 = try await store.addRelationship(
            from: projectX,
            to: decision1,
            type: .requires,
            confidence: 1.0
        )

        // Run transitive inference
        try await store.inferTransitiveRelationships()

        // Should infer: Alice involves_in Decision1
        let aliceConnected = try await store.getRelationshipsDeepResearch(for: alice)
        XCTAssertGreaterThan(aliceConnected.count, 1) // At least the inferred relationship
    }

    // MARK: - Metadata Tests

    func testRelationshipMetadata() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let metadata = ["since": "2025-01-01", "status": "active"]
        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            metadata: metadata
        )

        XCTAssertEqual(rel.metadata?["since"], "2025-01-01")
        XCTAssertEqual(rel.metadata?["status"], "active")
    }

    // MARK: - Relationship Types Tests

    func testAllRelationshipTypes() async {
        let person = await resolver.resolveEntity(name: "Person", category: .person)
        let project = await resolver.resolveEntity(name: "Project", category: .project)

        for type in RelationType.allCases {
            let rel = try await store.addRelationship(
                from: person,
                to: project,
                type: type
            )

            XCTAssertEqual(rel.relationType, type)
        }
    }

    // MARK: - Deletion Tests

    func testDeleteRelationship() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages
        )

        try await store.deleteRelationship(id: rel.id)

        let deleted = store.getRelationship(id: rel.id)
        XCTAssertNil(deleted)
    }

    // MARK: - Count Tests

    func testCountRelationships() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await resolver.resolveEntity(name: "ProjectY", category: .project)

        try await store.addRelationship(from: alice, to: projectX, type: .manages, confidence: 0.9)
        try await store.addRelationship(from: alice, to: projectY, type: .manages, confidence: 0.4)

        let totalCount = store.countRelationships()
        XCTAssertEqual(totalCount, 2)

        let hotCount = store.countRelationships(tier: "hot")
        XCTAssertEqual(hotCount, 1)

        let coldCount = store.countRelationships(tier: "cold")
        XCTAssertEqual(coldCount, 1)
    }

    // MARK: - Extraction Method Tests

    func testExtractionMethods() async throws {
        let alice = await resolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await resolver.resolveEntity(name: "ProjectX", category: .project)

        let userDefined = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            extractionMethod: "user_defined"
        )

        let aiInferred = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .works_with,
            confidence: 0.8,
            extractionMethod: "ai_inference"
        )

        let inferred = try await store.addRelationship(
            from: alice,
            to: projectX,
            type: .contributes_to,
            confidence: 0.5,
            extractionMethod: "inferred"
        )

        XCTAssertEqual(userDefined.extractionMethod, "user_defined")
        XCTAssertEqual(aiInferred.extractionMethod, "ai_inference")
        XCTAssertEqual(inferred.extractionMethod, "inferred")
    }
}
