//
//  Relationship.swift
//  Foundation Model Router
//
//  Typed relationships between entities with confidence scoring and tiers.
//  Implements Knowledge Graph Phase 2.
//

import Foundation
import GRDB

// MARK: - Relationship Type

/// Types of relationships between entities
public enum RelationType: String, Codable, CaseIterable, Sendable {
    // People relationships
    case manages
    case reports_to
    case works_with

    // Project relationships
    case depends_on
    case blocks
    case enables
    case owns
    case contributes_to

    // Document relationships
    case defined_in
    case referenced_by

    // Decision relationships
    case decided_by
    case approved_by
    case requires
    case involves

    // General relationships
    case related_to
}

// MARK: - Verification Action

/// User actions for relationship verification
public enum VerificationAction: String, Codable, Sendable {
    case approved
    case rejected
    case corrected
}

// MARK: - Relationship Model

/// Relationship between two entities with confidence and tier information
public struct Relationship: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var fromEntityId: String
    public var toEntityId: String
    public var relationType: RelationType
    public var strength: Double // 0-1 (legacy from memoryRelations)
    public var metadata: [String: String]? // Additional context
    public var confidence: Double // 0-1, relationship confidence
    public var extractionMethod: String // "user_defined", "ai_inference", "heuristic"
    public var isVerified: Bool // Has user reviewed this?
    public var verificationStatus: String // "pending", "approved", "rejected"
    public var tier: String // "hot" or "cold"
    public var createdAt: Int
    public var updatedAt: Int

    public init(
        id: String = UUID().uuidString,
        fromEntityId: String,
        toEntityId: String,
        relationType: RelationType,
        strength: Double = 1.0,
        metadata: [String: String]? = nil,
        confidence: Double = 1.0,
        extractionMethod: String = "user_defined",
        isVerified: Bool = false,
        verificationStatus: String = "pending",
        tier: String = "hot",
        createdAt: Int = Int(Date().timeIntervalSince1970),
        updatedAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.fromEntityId = fromEntityId
        self.toEntityId = toEntityId
        self.relationType = relationType
        self.strength = strength
        self.metadata = metadata
        self.confidence = confidence
        self.extractionMethod = extractionMethod
        self.isVerified = isVerified
        self.verificationStatus = verificationStatus
        self.tier = tier
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    // MARK: - Computed Properties

    /// Whether this is a high-confidence relationship (>80%)
    public var isHighConfidence: Bool {
        return confidence > 0.8
    }

    /// Whether this relationship was user-defined
    public var isUserDefined: Bool {
        return confidence == 1.0 && extractionMethod == "user_defined"
    }

    /// Whether this is an inferred relationship
    public var isInferred: Bool {
        return confidence < 1.0
    }

    /// Whether relationship is in hot tier (frequently used)
    public var isHotTier: Bool {
        return tier == "hot"
    }

    /// Whether this relationship needs verification
    public var needsVerification: Bool {
        return !isVerified && extractionMethod != "user_defined"
    }

    /// Display string for relationship type
    public var relationshipTypeDisplay: String {
        return relationType.rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }

    /// Confidence as percentage string
    public var confidencePercentage: String {
        return String(format: "%.0f%%", confidence * 100)
    }

}

// MARK: - Relationship Verification

/// Audit trail entry for relationship verification
public struct RelationshipVerification: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var relationshipId: String
    public var userId: String
    public var action: String // "approved", "rejected", "corrected"
    public var timestamp: Int
    public var notes: String?
    public var beforeMetadata: String? // JSON snapshot
    public var afterMetadata: String? // JSON snapshot

    public init(
        id: String = UUID().uuidString,
        relationshipId: String,
        userId: String,
        action: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        notes: String? = nil,
        beforeMetadata: String? = nil,
        afterMetadata: String? = nil
    ) {
        self.id = id
        self.relationshipId = relationshipId
        self.userId = userId
        self.action = action
        self.timestamp = timestamp
        self.notes = notes
        self.beforeMetadata = beforeMetadata
        self.afterMetadata = afterMetadata
    }
}
