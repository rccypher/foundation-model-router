//
//  VerificationModels.swift
//  Foundation Model Router
//
//  Data models for relationship verification UI.
//  Part of VerificationBrowser parallel implementation.
//

import Foundation

// MARK: - Verification Item

/// A relationship pending user verification with resolved entity names
public struct VerificationItem: Identifiable, Sendable {
    public let id: String
    public let relationshipId: String
    public let sourceEntityId: String
    public let targetEntityId: String
    public let relationshipType: RelationType
    public let confidence: Double
    public let extractionMethod: String
    public let extractedContext: String?
    public let createdAt: Int

    // Display helpers (resolved by VerificationManager)
    public var sourceEntityName: String?
    public var targetEntityName: String?
    public var confidenceLevel: ConfidenceLevel

    public init(
        id: String,
        relationshipId: String,
        sourceEntityId: String,
        targetEntityId: String,
        relationshipType: RelationType,
        confidence: Double,
        extractionMethod: String,
        extractedContext: String? = nil,
        createdAt: Int
    ) {
        self.id = id
        self.relationshipId = relationshipId
        self.sourceEntityId = sourceEntityId
        self.targetEntityId = targetEntityId
        self.relationshipType = relationshipType
        self.confidence = confidence
        self.extractionMethod = extractionMethod
        self.extractedContext = extractedContext
        self.createdAt = createdAt
        self.confidenceLevel = ConfidenceLevel.from(confidence)
    }
}

// MARK: - Confidence Level

/// Confidence level for UI display
public enum ConfidenceLevel: String, Sendable {
    case high      // >= 0.80
    case medium    // 0.60 - 0.79
    case low       // < 0.60

    public static func from(_ confidence: Double) -> ConfidenceLevel {
        if confidence >= 0.80 { return .high }
        if confidence >= 0.60 { return .medium }
        return .low
    }
}

// MARK: - Verification Action

/// User action on a verification item (distinct from VerificationAction in Relationship.swift)
public enum VerificationUIAction: String, Codable, Sendable {
    case approve
    case reject
    case adjustConfidence
    case skip
}

// MARK: - Verification Result

/// Result of a verification action
public struct VerificationResult: Sendable {
    public let relationshipId: String
    public let action: VerificationUIAction
    public let adjustedConfidence: Double?
    public let userNote: String?
    public let timestamp: Int

    public init(
        relationshipId: String,
        action: VerificationUIAction,
        adjustedConfidence: Double? = nil,
        userNote: String? = nil,
        timestamp: Int
    ) {
        self.relationshipId = relationshipId
        self.action = action
        self.adjustedConfidence = adjustedConfidence
        self.userNote = userNote
        self.timestamp = timestamp
    }
}

// MARK: - Verification Statistics

/// Verification workflow statistics
public struct VerificationStats: Sendable {
    public let totalPending: Int
    public let totalVerified: Int
    public let approvalRate: Double
    public let avgConfidenceApproved: Double
    public let avgConfidenceRejected: Double
    public let verificationsByType: [String: Int]

    public init(
        totalPending: Int,
        totalVerified: Int,
        approvalRate: Double,
        avgConfidenceApproved: Double = 0.0,
        avgConfidenceRejected: Double = 0.0,
        verificationsByType: [String: Int] = [:]
    ) {
        self.totalPending = totalPending
        self.totalVerified = totalVerified
        self.approvalRate = approvalRate
        self.avgConfidenceApproved = avgConfidenceApproved
        self.avgConfidenceRejected = avgConfidenceRejected
        self.verificationsByType = verificationsByType
    }
}

// MARK: - Verification Banner

/// Banner display data for inline verification prompts
public struct VerificationBanner: Sendable {
    public let message: String
    public let count: Int
    public let urgencyLevel: UrgencyLevel
    public let quickActions: [QuickAction]

    public enum UrgencyLevel: Sendable {
        case low      // < 10 pending
        case medium   // 10-50 pending
        case high     // > 50 pending
    }

    public struct QuickAction: Sendable {
        public let relationshipId: String
        public let displayText: String
        public let confidence: Double

        public init(relationshipId: String, displayText: String, confidence: Double) {
            self.relationshipId = relationshipId
            self.displayText = displayText
            self.confidence = confidence
        }
    }

    public init(
        message: String,
        count: Int,
        urgencyLevel: UrgencyLevel,
        quickActions: [QuickAction]
    ) {
        self.message = message
        self.count = count
        self.urgencyLevel = urgencyLevel
        self.quickActions = quickActions
    }
}
