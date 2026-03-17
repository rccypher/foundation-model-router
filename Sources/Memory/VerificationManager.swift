//
//  VerificationManager.swift
//  Foundation Model Router
//
//  Actor-based verification workflow coordinator.
//  Part of VerificationBrowser parallel implementation.
//

import Foundation

/// Manages relationship verification workflows
@globalActor
public actor VerificationManager {
    public static let shared = VerificationManager()

    private weak var memoryStore: MemoryStore?
    private weak var entityResolver: EntityResolver?
    private weak var relationshipStore: RelationshipStore?

    private init() {}

    // MARK: - Initialization

    /// Initialize with dependencies
    public func initialize(
        memoryStore: MemoryStore,
        entityResolver: EntityResolver,
        relationshipStore: RelationshipStore
    ) {
        self.memoryStore = memoryStore
        self.entityResolver = entityResolver
        self.relationshipStore = relationshipStore
    }

    // MARK: - Queue Management

    /// Get pending verifications with entity names resolved
    public func getPendingVerifications(limit: Int = 50) async throws -> [VerificationItem] {
        guard let store = memoryStore else { return [] }

        // Get unverified relationships
        let relationships = try await store.getUnverifiedRelationships(limit: limit)

        // Convert to VerificationItems and resolve names
        var items: [VerificationItem] = []
        for rel in relationships {
            var item = VerificationItem(
                id: UUID().uuidString,
                relationshipId: rel.id,
                sourceEntityId: rel.fromEntityId,
                targetEntityId: rel.toEntityId,
                relationshipType: rel.relationType,
                confidence: rel.confidence,
                extractionMethod: rel.extractionMethod,
                createdAt: rel.createdAt
            )

            // Resolve entity names
            item = try await resolveEntityNames(item)
            items.append(item)
        }

        return items
    }

    /// Get count of pending verifications
    public func getVerificationCount() async throws -> Int {
        guard let store = memoryStore else { return 0 }
        return try await store.countUnverifiedRelationships()
    }

    // MARK: - Verification Actions

    /// Approve a relationship
    public func approveRelationship(id: String, note: String? = nil) async throws {
        guard let store = relationshipStore,
              let memStore = memoryStore else { return }

        // Get relationship before verification

        _ = try await store.verifyRelationship(
            id: id,
            action: .approved,
            notes: note,
            userId: "user"
        )

        // Record feedback for ML training
        try await recordFeedback(
            relationshipId: id,
            action: "approve",
            oldConfidence: rel.confidence,
            newConfidence: rel.confidence,
            extractionMethod: rel.extractionMethod,
            relationshipType: rel.relationType.rawValue
        )
    }

    /// Reject a relationship
    public func rejectRelationship(id: String, note: String? = nil) async throws {
        guard let store = relationshipStore,
              let memStore = memoryStore else { return }

        // Get relationship before verification

        _ = try await store.verifyRelationship(
            id: id,
            action: .rejected,
            notes: note,
            userId: "user"
        )

        // Record feedback for ML training
        try await recordFeedback(
            relationshipId: id,
            action: "reject",
            oldConfidence: rel.confidence,
            newConfidence: rel.confidence,
            extractionMethod: rel.extractionMethod,
            relationshipType: rel.relationType.rawValue
        )
    }

    /// Adjust confidence and approve
    public func adjustRelationship(id: String, newConfidence: Double, note: String? = nil) async throws {
        guard let store = relationshipStore,
              let memStore = memoryStore else { return }

        // Get relationship before verification

        _ = try await store.verifyRelationship(
            id: id,
            action: .corrected,
            notes: note,
            userId: "user"
        )

        // Record feedback for ML training
        try await recordFeedback(
            relationshipId: id,
            action: "correct",
            oldConfidence: rel.confidence,
            newConfidence: newConfidence,
            extractionMethod: rel.extractionMethod,
            relationshipType: rel.relationType.rawValue
        )
    }

    /// Skip verification (defer to later)
    public func skipRelationship(id: String) async throws {
        // No-op for now; could track skip count in future
    }

    // MARK: - Batch Operations

    /// Approve all high-confidence relationships
    public func approveAllHighConfidence(threshold: Double = 0.85) async throws -> Int {
        let items = try await getPendingVerifications(limit: 1000)
        let highConfidence = items.filter { $0.confidence >= threshold }

        for item in highConfidence {
            try await approveRelationship(id: item.relationshipId)
        }

        return highConfidence.count
    }

    /// Reject all low-confidence relationships
    public func rejectAllLowConfidence(threshold: Double = 0.50) async throws -> Int {
        let items = try await getPendingVerifications(limit: 1000)
        let lowConfidence = items.filter { $0.confidence < threshold }

        for item in lowConfidence {
            try await rejectRelationship(id: item.relationshipId)
        }

        return lowConfidence.count
    }

    // MARK: - History

    /// Get verification history
    public func getVerificationHistory(limit: Int = 100) async throws -> [VerificationResult] {
        guard let store = memoryStore else { return [] }

        // Query relationshipVerifications table
        let verifications = try await store.getRecentVerifications(limit: limit)

        return verifications.map { verification in
            let action: VerificationUIAction
            switch verification.action {
            case "approved":
                action = .approve
            case "rejected":
                action = .reject
            case "corrected":
                action = .adjustConfidence
            default:
                action = .skip
            }

            return VerificationResult(
                relationshipId: verification.relationshipId,
                action: action,
                userNote: verification.notes,
                timestamp: verification.timestamp
            )
        }
    }

    // MARK: - Private Helpers

    private func resolveEntityNames(_ item: VerificationItem) async throws -> VerificationItem {
        guard let resolver = entityResolver else { return item }

        var updated = item

        if let sourceEntity = await resolver.getEntity(id: item.sourceEntityId) {
            updated.sourceEntityName = sourceEntity.canonicalName
        }

        if let targetEntity = await resolver.getEntity(id: item.targetEntityId) {
            updated.targetEntityName = targetEntity.canonicalName
        }

        return updated
    }

    // MARK: - ML Training Integration (Milestone C)

    private func recordFeedback(
        relationshipId: String,
        action: String,
        oldConfidence: Double,
        newConfidence: Double,
        extractionMethod: String,
        relationshipType: String
    ) async throws {
        guard let store = memoryStore else { return }

        let feedback = VerificationFeedback(
            relationshipId: relationshipId,
            action: action,
            oldConfidence: oldConfidence,
            newConfidence: newConfidence,
            extractionMethod: extractionMethod,
            relationshipType: relationshipType
        )

        try await store.insertVerificationFeedback(feedback)
    }
}
