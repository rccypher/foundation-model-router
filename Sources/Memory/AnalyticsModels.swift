//
//  AnalyticsModels.swift
//  Foundation Model Router
//
//  Data models for analytics collection and dashboard display.
//  Part of Milestone E: Analytics Dashboard.
//

import Foundation
import GRDB

// MARK: - Analytics Event

/// Raw analytics event collected from system activities
public struct AnalyticsEvent: Sendable {
    public let id: String
    public let eventType: String // "verification", "user_behavior", "performance"
    public let relationshipId: String?
    public let action: String? // "approve", "reject"
    public let metadata: [String: AnyCodable]?
    public let timestamp: Int

    public init(
        id: String = UUID().uuidString,
        eventType: String,
        relationshipId: String? = nil,
        action: String? = nil,
        metadata: [String: AnyCodable]? = nil,
        timestamp: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.eventType = eventType
        self.relationshipId = relationshipId
        self.action = action
        self.metadata = metadata
        self.timestamp = timestamp
    }
}

// MARK: - Database Codable Support

/// Database row for analytics events
private struct AnalyticsEventRow: Codable, FetchableRecord, PersistableRecord {
    let id: String
    let eventType: String
    let relationshipId: String?
    let action: String?
    let metadata: String? // Stored as JSON string
    let timestamp: Int
}

/// Type-erased codable wrapper for arbitrary values
public enum AnyCodable: Codable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AnyCodable])
    case object([String: AnyCodable])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let double = try? container.decode(Double.self) {
            self = .double(double)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([AnyCodable].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: AnyCodable].self) {
            self = .object(object)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode AnyCodable"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let bool):
            try container.encode(bool)
        case .int(let int):
            try container.encode(int)
        case .double(let double):
            try container.encode(double)
        case .string(let string):
            try container.encode(string)
        case .array(let array):
            try container.encode(array)
        case .object(let object):
            try container.encode(object)
        }
    }
}

// MARK: - Trend Point

/// Single data point for trend visualization
public struct TrendPoint: Sendable {
    public let date: Date
    public let value: Double
    public let label: String

    public init(date: Date, value: Double, label: String) {
        self.date = date
        self.value = value
        self.label = label
    }
}

// MARK: - Insight

/// Actionable insight generated from analytics data
public struct Insight: Sendable {
    public let title: String
    public let description: String
    public let recommendation: String?
    public let metric: Double
    public let trend: String // "up", "down", "stable"

    public init(
        title: String,
        description: String,
        recommendation: String? = nil,
        metric: Double,
        trend: String
    ) {
        self.title = title
        self.description = description
        self.recommendation = recommendation
        self.metric = metric
        self.trend = trend
    }
}

// MARK: - Metrics Snapshot

/// Complete metrics snapshot at a point in time
public struct MetricsSnapshot: Sendable {
    public let timestamp: Int
    public let approvalRate: Double
    public let pendingCount: Int
    public let verifiedCount: Int
    public let avgConfidence: Double
    public let verificationVelocity: Double // items per day
    public let topRelationship: String?
    public let topRelationshipAccuracy: Double?

    public init(
        timestamp: Int = Int(Date().timeIntervalSince1970),
        approvalRate: Double,
        pendingCount: Int,
        verifiedCount: Int,
        avgConfidence: Double,
        verificationVelocity: Double,
        topRelationship: String? = nil,
        topRelationshipAccuracy: Double? = nil
    ) {
        self.timestamp = timestamp
        self.approvalRate = approvalRate
        self.pendingCount = pendingCount
        self.verifiedCount = verifiedCount
        self.avgConfidence = avgConfidence
        self.verificationVelocity = verificationVelocity
        self.topRelationship = topRelationship
        self.topRelationshipAccuracy = topRelationshipAccuracy
    }
}

// MARK: - Performance Metrics

/// System performance metrics
public struct PerformanceMetrics: Sendable {
    public let dashboardRenderTime: Int // milliseconds
    public let dataProcessingTime: Int // milliseconds
    public let queryLatency: Int // milliseconds
    public let eventBufferSize: Int
    public let eventFlushFrequency: Int // seconds
    public let memoryUsage: Int // bytes

    public init(
        dashboardRenderTime: Int,
        dataProcessingTime: Int,
        queryLatency: Int,
        eventBufferSize: Int,
        eventFlushFrequency: Int,
        memoryUsage: Int
    ) {
        self.dashboardRenderTime = dashboardRenderTime
        self.dataProcessingTime = dataProcessingTime
        self.queryLatency = queryLatency
        self.eventBufferSize = eventBufferSize
        self.eventFlushFrequency = eventFlushFrequency
        self.memoryUsage = memoryUsage
    }
}
