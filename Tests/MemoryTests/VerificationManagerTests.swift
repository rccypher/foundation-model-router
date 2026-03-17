//
//  VerificationManagerTests.swift
//  Foundation Model Router Tests
//
//  Unit tests for verification manager and related verification components.
//  Tests for all four workstreams of the VerificationBrowser implementation.
//

import XCTest
@testable import Models

class VerificationManagerTests: XCTestCase {

    var memoryStore: MemoryStore!
    var entityResolver: EntityResolver!
    var relationshipStore: RelationshipStore!
    var verificationManager: VerificationManager!

    override func setUp() async throws {
        try await super.setUp()
        memoryStore = try MemoryStore()
        entityResolver = EntityResolver()
        entityResolver.initialize(memoryStore: memoryStore, vectorManager: nil)
        relationshipStore = RelationshipStore()
        relationshipStore.initialize(memoryStore: memoryStore)

        verificationManager = VerificationManager.shared
        verificationManager.initialize(
            memoryStore: memoryStore,
            entityResolver: entityResolver,
            relationshipStore: relationshipStore
        )
    }

    override func tearDown() async throws {
        try await relationshipStore.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - Workstream 1: VerificationManager Tests

    func testGetPendingVerifications() async throws {
        // Create test entities
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Create an unverified relationship
        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75,
            extractionMethod: "inferred"
        )

        // Get pending verifications
        let items = try await verificationManager.getPendingVerifications(limit: 50)

        XCTAssertGreaterThan(items.count, 0)
        XCTAssertEqual(items.first?.relationshipId, rel.id)
        XCTAssertEqual(items.first?.confidence, 0.75)
        XCTAssertEqual(items.first?.sourceEntityName, "Alice")
        XCTAssertEqual(items.first?.targetEntityName, "ProjectX")
    }

    func testGetVerificationCount() async throws {
        // Create test entities
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)

        // Create multiple unverified relationships
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: bob,
            to: projectX,
            type: .contributes_to,
            confidence: 0.80,
            extractionMethod: "inferred"
        )

        // Get count
        let count = try await verificationManager.getVerificationCount()
        XCTAssertEqual(count, 2)
    }

    func testApproveRelationship() async throws {
        // Create test entities
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Create an unverified relationship
        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75,
            extractionMethod: "inferred"
        )

        // Approve it
        try await verificationManager.approveRelationship(id: rel.id, note: "Looks good")

        // Verify the relationship is now marked as verified
        let updatedRel = relationshipStore.getRelationship(id: rel.id)
        XCTAssertTrue(updatedRel?.isVerified ?? false)
        XCTAssertEqual(updatedRel?.verificationStatus, "approved")
    }
}
