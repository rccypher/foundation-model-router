//
//  VerificationFeedback.swift
//  Foundation Model Router
//
//  Stores user feedback on verification actions for ML training.
//  Part of Milestone C: ML Training Integration.
//

import Foundation

/// Record of a user's verification decision for ML training
public struct VerificationFeedback: Sendable, Codable {
    public let id: String
    public let relationshipId: String
    public let action: String // "approve", "reject", "correct"
    public let oldConfidence: Double
    public let newConfidence: Double
    public let extractionMethod: String
    public let relationshipType: String
    public let timestamp: Int
    public let userNote: String?

    public init(
        id: String = UUID().uuidString,
        relationshipId: String,
        action: String,
        oldConfidence: Double,
        newConfidence: Double,
        extractionMethod: String,
        relationshipType: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        userNote: String? = nil
    ) {
        self.id = id
        self.relationshipId = relationshipId
        self.action = action
        self.oldConfidence = oldConfidence
        self.newConfidence = newConfidence
        self.extractionMethod = extractionMethod
        self.relationshipType = relationshipType
        self.timestamp = timestamp
        self.userNote = userNote
    }
}
