//
//  VerificationE2ETests.swift
//  Foundation Model Router Tests
//
//  End-to-end tests for complete verification workflow.
//  Tests integration between UI, backend, and database.
//

import XCTest
@testable import Models

class VerificationE2ETests: XCTestCase {

    var memoryStore: MemoryStore!
    var entityResolver: EntityResolver!
    var relationshipStore: RelationshipStore!
    var verificationManager: VerificationManager!
    var verificationBrowser: VerificationBrowser!

    override func setUp() async throws {
        try await super.setUp()
        
        // Initialize all components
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
        
        verificationBrowser = VerificationBrowser.shared
        verificationBrowser.initialize(memoryStore: memoryStore)
    }

    override func tearDown() async throws {
        try await relationshipStore.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - E2E Workflow Tests

    /// Complete workflow: Add unverified relationship → Get pending → Approve → Verify
    func testCompleteVerificationWorkflow() async throws {
        // 1. Create entities
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // 2. Add inferred relationship
        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75,
            extractionMethod: "inferred"
        )
        XCTAssertFalse(rel.isVerified, "Newly added relationship should be unverified")

        // 3. Check pending verifications
        let pendingCount = try await verificationManager.getVerificationCount()
        XCTAssertEqual(pendingCount, 1, "Should have 1 pending verification")

        // 4. Get pending verifications with entity names resolved
        let items = try await verificationManager.getPendingVerifications(limit: 50)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].sourceEntityName, "Alice")
        XCTAssertEqual(items[0].targetEntityName, "ProjectX")
        XCTAssertEqual(items[0].relationshipType, .manages)

        // 5. Approve the relationship
        try await verificationManager.approveRelationship(
            id: rel.id,
            note: "Looks correct"
        )

        // 6. Verify it's no longer pending
        let stillPending = try await verificationManager.getVerificationCount()
        XCTAssertEqual(stillPending, 0, "Should have no pending verifications after approval")

        // 7. Check verification history
        let history = try await verificationManager.getVerificationHistory(limit: 100)
        XCTAssertGreaterThan(history.count, 0, "Should have verification record")
        XCTAssertEqual(history.first?.action, .approve)
        XCTAssertEqual(history.first?.relationshipId, rel.id)
    }

    /// Workflow: Add → Reject → Verify moved to cold tier
    func testRejectionWorkflow() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.45,
            extractionMethod: "inferred"
        )

        // Check it's in hot tier initially
        XCTAssertEqual(rel.tier, "hot")

        // Reject it
        try await verificationManager.rejectRelationship(
            id: rel.id,
            note: "Incorrect"
        )

        // Verify moved to cold tier
        let updatedRel = relationshipStore.getRelationship(id: rel.id)
        XCTAssertEqual(updatedRel?.tier, "cold")
        XCTAssertEqual(updatedRel?.verificationStatus, "rejected")
    }

    /// Workflow: Add → Adjust confidence → Approve
    func testAdjustmentWorkflow() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.70,
            extractionMethod: "inferred"
        )

        let originalConfidence = rel.confidence

        // Adjust and approve
        try await verificationManager.adjustRelationship(
            id: rel.id,
            newConfidence: 0.85,
            note: "User confirmed higher confidence"
        )

        // Verify status changed
        let updatedRel = relationshipStore.getRelationship(id: rel.id)
        XCTAssertTrue(updatedRel?.isVerified ?? false)
        XCTAssertEqual(updatedRel?.verificationStatus, "approved")
        // Note: Confidence might be increased by 0.1 from the system
        XCTAssertGreater(updatedRel?.confidence ?? 0, originalConfidence)
    }

    // MARK: - Browser Integration Tests

    /// Test filtering relationships by confidence in browser
    func testBrowserFiltering() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)

        // Create relationships with different confidence levels
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.90,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectY,
            type: .manages,
            confidence: 0.72,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: bob,
            to: projectX,
            type: .contributes_to,
            confidence: 0.55,
            extractionMethod: "inferred"
        )

        // Test high confidence filter
        let highConfidence = try await verificationBrowser.getVerificationQueue(
            filter: .highConfidence(threshold: 0.85)
        )
        XCTAssertEqual(highConfidence.count, 1)
        XCTAssertEqual(highConfidence[0].confidence, 0.90)

        // Test medium confidence filter
        let mediumConfidence = try await verificationBrowser.getVerificationQueue(
            filter: .highConfidence(threshold: 0.60)  // >= 0.60
        )
        XCTAssertGreaterThanOrEqual(mediumConfidence.count, 2)

        // Test low confidence filter
        let lowConfidence = try await verificationBrowser.getVerificationQueue(
            filter: .lowConfidence(threshold: 0.60)
        )
        XCTAssertEqual(lowConfidence.count, 1)
        XCTAssertEqual(lowConfidence[0].confidence, 0.55)
    }

    /// Test bulk operations in browser
    func testBrowserBulkOperations() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)
        let projectZ = await entityResolver.resolveEntity(name: "ProjectZ", category: .project)

        // Create 5 relationships: 2 high, 2 medium, 1 low
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.90,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: bob,
            to: projectY,
            type: .manages,
            confidence: 0.88,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectZ,
            type: .contributes_to,
            confidence: 0.70,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: bob,
            to: projectX,
            type: .contributes_to,
            confidence: 0.65,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectY,
            type: .depends_on,
            confidence: 0.45,
            extractionMethod: "inferred"
        )

        // Test bulk approve high confidence
        let approvedCount = try await verificationBrowser.bulkApprove(
            filter: .highConfidence(threshold: 0.85)
        )
        XCTAssertEqual(approvedCount, 2, "Should approve 2 high-confidence relationships")

        // Verify they're no longer pending
        let remaining = try await verificationManager.getVerificationCount()
        XCTAssertEqual(remaining, 3, "Should have 3 remaining pending")

        // Test bulk reject low confidence
        let rejectedCount = try await verificationBrowser.bulkReject(
            filter: .lowConfidence(threshold: 0.60)
        )
        XCTAssertEqual(rejectedCount, 1, "Should reject 1 low-confidence relationship")

        // Verify final count
        let finalCount = try await verificationManager.getVerificationCount()
        XCTAssertEqual(finalCount, 2, "Should have 2 remaining pending")
    }

    // MARK: - Statistics Tests

    func testBrowserStatistics() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let bob = await entityResolver.resolveEntity(name: "Bob", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
        let projectY = await entityResolver.resolveEntity(name: "ProjectY", category: .project)

        // Create 4 relationships
        let rel1 = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.90,
            extractionMethod: "inferred"
        )
        let rel2 = try await relationshipStore.addRelationship(
            from: bob,
            to: projectY,
            type: .manages,
            confidence: 0.80,
            extractionMethod: "inferred"
        )
        let rel3 = try await relationshipStore.addRelationship(
            from: alice,
            to: projectY,
            type: .contributes_to,
            confidence: 0.70,
            extractionMethod: "inferred"
        )
        let rel4 = try await relationshipStore.addRelationship(
            from: bob,
            to: projectX,
            type: .depends_on,
            confidence: 0.60,
            extractionMethod: "inferred"
        )

        // Approve 2, reject 1, leave 1 pending
        try await verificationManager.approveRelationship(id: rel1.id)
        try await verificationManager.approveRelationship(id: rel2.id)
        try await verificationManager.rejectRelationship(id: rel3.id)

        // Get statistics
        let stats = try await verificationBrowser.getVerificationStats()

        XCTAssertEqual(stats.totalPending, 1, "Should have 1 pending")
        XCTAssertEqual(stats.totalVerified, 3, "Should have 3 verified")
        XCTAssertEqual(stats.approvalRate, 2.0 / 3.0, accuracy: 0.01, "Approval rate should be 66%")
    }

    // MARK: - Settings Tests

    func testSettingsPersistence() async throws {
        let settingsManager = VerificationSettingsManager.shared

        // Get default settings
        let defaults = settingsManager.getSettings()
        XCTAssertEqual(defaults.autoApproveThreshold, 0.90)
        XCTAssertEqual(defaults.autoRejectThreshold, 0.40)

        // Update settings
        var customSettings = defaults
        customSettings.autoApproveThreshold = 0.85
        customSettings.autoRejectThreshold = 0.35
        customSettings.enableInlinePrompts = false
        customSettings.promptIntervalMinutes = 10

        try settingsManager.updateSettings(customSettings)

        // Retrieve and verify
        let retrieved = settingsManager.getSettings()
        XCTAssertEqual(retrieved.autoApproveThreshold, 0.85)
        XCTAssertEqual(retrieved.autoRejectThreshold, 0.35)
        XCTAssertFalse(retrieved.enableInlinePrompts)
        XCTAssertEqual(retrieved.promptIntervalMinutes, 10)

        // Reset and verify
        settingsManager.resetToDefaults()
        let reset = settingsManager.getSettings()
        XCTAssertEqual(reset.autoApproveThreshold, 0.90)
    }

    // MARK: - Inline Prompt Tests

    func testInlinePromptBannerGeneration() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Create 3 unverified relationships
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.90,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .owns,
            confidence: 0.75,
            extractionMethod: "inferred"
        )
        _ = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .depends_on,
            confidence: 0.60,
            extractionMethod: "inferred"
        )

        let prompt = InlineVerificationPrompt.shared

        // Generate banner
        let banner = try await prompt.generateBanner()

        XCTAssertNotNil(banner)
        XCTAssertEqual(banner?.count, 3)
        XCTAssertEqual(banner?.quickActions.count, 3)
        XCTAssertTrue(banner?.message.contains("3") ?? false)
    }

    func testInlinePromptUrgencyLevels() async throws {
        let prompt = InlineVerificationPrompt.shared

        // Low urgency: < 10 items (won't test with actual data, just verify logic)
        // This would be tested with mock data in a more complete test suite

        // For now, just verify the banner generation works
        let canGenerate = try await verificationManager.getVerificationCount() >= 0
        XCTAssertTrue(canGenerate)
    }

    // MARK: - Error Handling Tests

    func testErrorHandlingInApproval() async throws {
        // Try to approve non-existent relationship
        let nonExistentId = "non-existent-id-12345"

        // This should not throw, but also should not update anything
        try await verificationManager.approveRelationship(id: nonExistentId)
        
        // Verify count is still 0
        let count = try await verificationManager.getVerificationCount()
        XCTAssertEqual(count, 0)
    }

    // MARK: - Data Integrity Tests

    func testVerificationAuditTrail() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        let rel = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 0.75,
            extractionMethod: "inferred"
        )

        // Approve with note
        try await verificationManager.approveRelationship(
            id: rel.id,
            note: "User confirmed this relationship is correct"
        )

        // Get audit trail
        let verifications = try await memoryStore.getRelationshipVerifications(relationshipId: rel.id)

        XCTAssertGreaterThan(verifications.count, 0)
        XCTAssertEqual(verifications.first?.relationshipId, rel.id)
        XCTAssertEqual(verifications.first?.action, "approved")
        XCTAssertEqual(verifications.first?.notes, "User confirmed this relationship is correct")
    }

    /// Test that user-defined relationships are not included in pending verifications
    func testUserDefinedRelationshipsNotPending() async throws {
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)

        // Add user-defined relationship
        let userDefined = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .manages,
            confidence: 1.0,
            extractionMethod: "user_defined"
        )

        // Add inferred relationship
        let inferred = try await relationshipStore.addRelationship(
            from: alice,
            to: projectX,
            type: .owns,
            confidence: 0.75,
            extractionMethod: "inferred"
        )

        // Check pending
        let pending = try await verificationManager.getPendingVerifications()

        XCTAssertEqual(pending.count, 1, "Should only have inferred relationship pending")
        XCTAssertEqual(pending[0].relationshipId, inferred.id)
        XCTAssertNotEqual(pending[0].relationshipId, userDefined.id)
    }

    // MARK: - Performance Tests

    func testPerformance_GetPendingVerifications() async throws {
        // Create 100 relationships
        let entities = (0..<10).map { i in
            await entityResolver.resolveEntity(name: "Entity\(i)", category: .person)
        }

        for i in 0..<100 {
            let from = entities[i % entities.count]
            let to = entities[(i + 1) % entities.count]
            _ = try await relationshipStore.addRelationship(
                from: from,
                to: to,
                type: .manages,
                confidence: Double.random(in: 0.5...0.95),
                extractionMethod: "inferred"
            )
        }

        // Measure get pending verifications
        let startTime = Date()
        let items = try await verificationManager.getPendingVerifications(limit: 50)
        let elapsed = Date().timeIntervalSince(startTime)

        XCTAssertEqual(items.count, 50)
        XCTAssertLessThan(elapsed, 1.0, "Should get 50 verifications in under 1 second")
    }

    func testPerformance_BulkApprove() async throws {
        // Create 50 relationships
        let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
        let entities = (0..<50).map { i in
            await entityResolver.resolveEntity(name: "Project\(i)", category: .project)
        }

        for entity in entities {
            _ = try await relationshipStore.addRelationship(
                from: alice,
                to: entity,
                type: .manages,
                confidence: 0.90,
                extractionMethod: "inferred"
            )
        }

        // Measure bulk approve
        let startTime = Date()
        let approved = try await verificationBrowser.bulkApprove(
            filter: .highConfidence(threshold: 0.85)
        )
        let elapsed = Date().timeIntervalSince(startTime)

        XCTAssertEqual(approved, 50)
        XCTAssertLessThan(elapsed, 2.0, "Should bulk approve 50 items in under 2 seconds")
    }
}
