//
//  RelationshipStore.swift
//  Foundation Model Router
//
//  Relationship management with hot/cold tiering and user verification.
//  Global Actor prevents contention with MemoryStore writes.
//  Implements Knowledge Graph Phase 2.
//

import Foundation
import GRDB

// MARK: - Global Actor for Relationship Store

@globalActor
public actor RelationshipStore {
    public static let shared = RelationshipStore()

    // MARK: - Properties

    private weak var memoryStore: MemoryStore?
    private var relationships: [String: Relationship] = [:] // id -> Relationship
    private var entityRelationshipIndex: [String: [String]] = [:] // entityId -> relationshipIds

    // MARK: - Constants

    private static let HIGH_CONFIDENCE_THRESHOLD = 0.8
    private static let COLD_TIER_CONFIDENCE_THRESHOLD = 0.8

    // MARK: - Initialization

    public init() {}

    /// Inject dependencies after creation
    public func initialize(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    // MARK: - Relationship CRUD

    /// Add a new relationship between entities
    public func addRelationship(
        from: Entity,
        to: Entity,
        type: RelationType,
        confidence: Double = 1.0,
        metadata: [String: String]? = nil,
        extractionMethod: String = "user_defined"
    ) async throws -> Relationship {
        // Determine tier based on confidence
        let tier = confidence > Self.COLD_TIER_CONFIDENCE_THRESHOLD ? "hot" : "cold"

        let relationship = Relationship(
            fromEntityId: from.id,
            toEntityId: to.id,
            relationType: type,
            metadata: metadata,
            confidence: confidence,
            extractionMethod: extractionMethod,
            isVerified: confidence == 1.0, // User-defined relationships are pre-verified
            verificationStatus: confidence == 1.0 ? "approved" : "pending",
            tier: tier
        )

        // Store in memory
        relationships[relationship.id] = relationship

        // Update index
        if entityRelationshipIndex[from.id] == nil {
            entityRelationshipIndex[from.id] = []
        }
        entityRelationshipIndex[from.id]?.append(relationship.id)

        if entityRelationshipIndex[to.id] == nil {
            entityRelationshipIndex[to.id] = []
        }
        entityRelationshipIndex[to.id]?.append(relationship.id)

        // Persist to database
        if let store = memoryStore {
            try await store.insertRelationship(relationship)
        }

        return relationship
    }

    /// Get relationships for an entity
    public func getRelationships(
        for entity: Entity,
        type: RelationType? = nil,
        tier: String = "hot"
    ) async throws -> [Relationship] {
        guard let relationshipIds = entityRelationshipIndex[entity.id] else {
            return []
        }

        var results: [Relationship] = []

        for id in relationshipIds {
            guard let rel = relationships[id] else { continue }

            // Filter by tier
            if rel.tier != tier {
                continue
            }

            // Filter by type if specified
            if let typeFilter = type, rel.relationType != typeFilter {
                continue
            }

            results.append(rel)
        }

        return results
    }

    /// Get relationships with deep research (includes cold tier)
    public func getRelationshipsDeepResearch(
        for entity: Entity,
        type: RelationType? = nil
    ) async throws -> [Relationship] {
        guard let relationshipIds = entityRelationshipIndex[entity.id] else {
            return []
        }

        var results: [Relationship] = []

        for id in relationshipIds {
            guard let rel = relationships[id] else { continue }

            // Filter by type if specified
            if let typeFilter = type, rel.relationType != typeFilter {
                continue
            }

            results.append(rel)
        }

        return results
    }

    /// Verify a relationship (user approval workflow)
    public func verifyRelationship(
        id: String,
        action: VerificationAction,
        notes: String? = nil,
        userId: String = "user"
    ) async throws -> RelationshipVerification {
        guard var rel = relationships[id] else {
            throw RelationshipStoreError.relationshipNotFound
        }

        let beforeMetadata = try JSONEncoder().encode(rel.metadata ?? [:])

        // Apply verification action
        switch action {
        case .approved:
            rel.isVerified = true
            rel.verificationStatus = "approved"

        case .rejected:
            rel.verificationStatus = "rejected"
            // Move to cold tier
            rel.tier = "cold"

        case .corrected:
            // Confidence increases for corrected relationships
            rel.confidence = min(rel.confidence + 0.1, 1.0)
            rel.isVerified = true
            rel.verificationStatus = "approved"
        }

        rel.updatedAt = Int(Date().timeIntervalSince1970)

        // Update store
        relationships[rel.id] = rel
        if let store = memoryStore {
            try await store.updateRelationship(rel)
        }

        // Log verification
        let afterMetadata = try JSONEncoder().encode(rel.metadata ?? [:])
        let verification = RelationshipVerification(
            relationshipId: id,
            userId: userId,
            action: action.rawValue,
            notes: notes,
            beforeMetadata: String(data: beforeMetadata, encoding: .utf8),
            afterMetadata: String(data: afterMetadata, encoding: .utf8)
        )

        if let store = memoryStore {
            try await store.insertRelationshipVerification(verification)
        }

        return verification
    }

    /// Infer transitive relationships
    /// Example: If Alice manages ProjectX and ProjectX requires Decision1,
    /// then infer Alice involves_in Decision1
    public func inferTransitiveRelationships() async throws {
        let allRelationships = Array(relationships.values)

        for rel1 in allRelationships {
            // Find relationships where rel1.to is rel2.from
            for rel2 in allRelationships {
                if rel1.toEntityId == rel2.fromEntityId {
                    // Check if transitive relationship already exists
                    let transitiveExists = relationships.values.contains { rel in
                        rel.fromEntityId == rel1.fromEntityId &&
                            rel.toEntityId == rel2.toEntityId &&
                            rel.relationType == .involves
                    }

                    if !transitiveExists {
                        // Create transitive relationship with lower confidence
                        let transitiveConfidence = (rel1.confidence + rel2.confidence) / 2 * 0.9
                        _ = try await addRelationship(
                            from: Entity(id: rel1.fromEntityId, canonicalName: "", category: .person),
                            to: Entity(id: rel2.toEntityId, canonicalName: "", category: .person),
                            type: .involves,
                            confidence: transitiveConfidence,
                            extractionMethod: "inferred"
                        )
                    }
                }
            }
        }
    }

    /// Get relationship by ID
    public func getRelationship(id: String) -> Relationship? {
        return relationships[id]
    }

    /// Delete relationship
    public func deleteRelationship(id: String) async throws {
        guard let rel = relationships.removeValue(forKey: id) else {
            throw RelationshipStoreError.relationshipNotFound
        }

        // Update indexes
        if var fromRels = entityRelationshipIndex[rel.fromEntityId] {
            fromRels.removeAll { $0 == id }
            if fromRels.isEmpty {
                entityRelationshipIndex.removeValue(forKey: rel.fromEntityId)
            } else {
                entityRelationshipIndex[rel.fromEntityId] = fromRels
            }
        }

        if var toRels = entityRelationshipIndex[rel.toEntityId] {
            toRels.removeAll { $0 == id }
            if toRels.isEmpty {
                entityRelationshipIndex.removeValue(forKey: rel.toEntityId)
            } else {
                entityRelationshipIndex[rel.toEntityId] = toRels
            }
        }

        // Persist deletion
        if let store = memoryStore {
            try await store.deleteRelationship(id: id)
        }
    }

    /// Reset all relationships (for testing)
    public func reset() async {
        relationships.removeAll()
        entityRelationshipIndex.removeAll()
    }

    /// Count total relationships
    public func countRelationships(tier: String? = nil) -> Int {
        if let tierFilter = tier {
            return relationships.values.filter { $0.tier == tierFilter }.count
        }
        return relationships.count
    }

    // MARK: - Analytics Methods (Milestone E)

    /// Count unverified relationships
    public func countUnverifiedRelationships() async throws -> Int {
        return relationships.values.filter { !$0.isVerified }.count
    }

    /// Count verified relationships
    public func countVerifiedRelationships() async throws -> Int {
        return relationships.values.filter { $0.isVerified }.count
    }

    /// Count high confidence relationships
    public func countHighConfidenceRelationships() async throws -> Int {
        return relationships.values.filter { $0.confidence > 0.8 }.count
    }

    /// Get average confidence across all relationships
    public func getAverageConfidence() async throws -> Double {
        guard !relationships.isEmpty else { return 0.0 }
        let total = relationships.values.map { $0.confidence }.reduce(0, +)
        return total / Double(relationships.count)
    }

    /// Get top approved relationships
    public func getTopApprovedRelationships(limit: Int = 5) async throws -> [Relationship] {
        return relationships.values
            .filter { $0.verificationStatus == "approved" }
            .sorted { $0.confidence > $1.confidence }
            .prefix(limit)
            .map { $0 }
    }

    /// Get relationship type distribution
    public func getRelationshipTypeDistribution() async throws -> [String: Int] {
        var distribution: [String: Int] = [:]
        for relationship in relationships.values {
            let typeKey = relationship.relationType.rawValue
            distribution[typeKey, default: 0] += 1
        }
        return distribution
    }

    /// Get relationships needing verification
    public func getUnverifiedRelationships(limit: Int = 50) async throws -> [Relationship] {
        return relationships.values
            .filter { !$0.isVerified }
            .sorted { $0.confidence > $1.confidence }
            .prefix(limit)
            .map { $0 }
    }

    /// Count unverified relationships
    public func getUnverifiedRelationshipsCount() async throws -> Int {
        return relationships.values.filter { !$0.isVerified }.count
    }

    // MARK: - Confidence Adjustment (Milestone C)

    /// Update confidence for a relationship
    public func updateConfidence(id: String, newConfidence: Double) async throws {
        guard var rel = relationships[id] else {
            throw RelationshipStoreError.relationshipNotFound
        }

        // Clamp confidence to 0-1
        rel.confidence = min(max(newConfidence, 0.0), 1.0)
        rel.updatedAt = Int(Date().timeIntervalSince1970)

        // Update store
        relationships[rel.id] = rel

        // Persist to database
        if let store = memoryStore {
            try await store.updateRelationship(rel)
        }
    }
}

// MARK: - Errors

public enum RelationshipStoreError: Error {
    case relationshipNotFound
    case invalidEntityReference
}
