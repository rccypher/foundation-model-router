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

// MARK: - Predictive Metrics

/// Forecast data for future predictions
public struct PredictiveMetrics: Sendable {
    public let metric: String
    public let currentValue: Double
    public let forecastedValues: [TrendPoint] // 7-day forecast
    public let confidence: Double // 0.0-1.0
    public let trend: String // "up", "down", "stable"

    public init(
        metric: String,
        currentValue: Double,
        forecastedValues: [TrendPoint],
        confidence: Double,
        trend: String
    ) {
        self.metric = metric
        self.currentValue = currentValue
        self.forecastedValues = forecastedValues
        self.confidence = confidence
        self.trend = trend
    }
}

// MARK: - Anomaly Detection

/// Detected anomaly in analytics data
public struct AnomalyDetection: Sendable {
    public let timestamp: Int
    public let metric: String
    public let expectedValue: Double
    public let actualValue: Double
    public let deviation: Double // percentage from expected
    public let severity: String // "low", "medium", "high"
    public let description: String

    public init(
        timestamp: Int,
        metric: String,
        expectedValue: Double,
        actualValue: Double,
        deviation: Double,
        severity: String,
        description: String
    ) {
        self.timestamp = timestamp
        self.metric = metric
        self.expectedValue = expectedValue
        self.actualValue = actualValue
        self.deviation = deviation
        self.severity = severity
        self.description = description
    }
}

// MARK: - Goal Tracking

/// Goal for tracking and achieving targets
public struct AnalyticsGoal: Sendable {
    public let id: String
    public let name: String
    public let metric: String
    public let targetValue: Double
    public let currentValue: Double
    public let deadline: Int // timestamp
    public let createdAt: Int // timestamp
    public let status: String // "on_track", "at_risk", "completed", "failed"

    public init(
        id: String = UUID().uuidString,
        name: String,
        metric: String,
        targetValue: Double,
        currentValue: Double,
        deadline: Int,
        createdAt: Int = Int(Date().timeIntervalSince1970),
        status: String = "on_track"
    ) {
        self.id = id
        self.name = name
        self.metric = metric
        self.targetValue = targetValue
        self.currentValue = currentValue
        self.deadline = deadline
        self.createdAt = createdAt
        self.status = status
    }
}

// MARK: - Alert Configuration

/// Alert rule for analytics thresholds
public struct AnalyticsAlert: Sendable {
    public let id: String
    public let name: String
    public let metric: String
    public let condition: String // "greater_than", "less_than", "equals"
    public let threshold: Double
    public let enabled: Bool
    public let createdAt: Int

    public init(
        id: String = UUID().uuidString,
        name: String,
        metric: String,
        condition: String,
        threshold: Double,
        enabled: Bool = true,
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.metric = metric
        self.condition = condition
        self.threshold = threshold
        self.enabled = enabled
        self.createdAt = createdAt
    }
}

// MARK: - User Segment

/// User segment for slicing analytics data
public struct UserSegment: Sendable {
    public let id: String
    public let name: String
    public let criteria: [String: AnyCodable]
    public let userCount: Int
    public let createdAt: Int

    public init(
        id: String = UUID().uuidString,
        name: String,
        criteria: [String: AnyCodable],
        userCount: Int = 0,
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.criteria = criteria
        self.userCount = userCount
        self.createdAt = createdAt
    }
}

// MARK: - A/B Test

/// A/B test metrics comparison
public struct ABTestMetrics: Sendable {
    public let id: String
    public let name: String
    public let controlMetric: Double
    public let treatmentMetric: Double
    public let improvement: Double // percentage
    public let pValue: Double // statistical significance
    public let sampleSize: Int
    public let status: String // "running", "completed", "inconclusive"

    public init(
        id: String = UUID().uuidString,
        name: String,
        controlMetric: Double,
        treatmentMetric: Double,
        improvement: Double,
        pValue: Double,
        sampleSize: Int,
        status: String = "running"
    ) {
        self.id = id
        self.name = name
        self.controlMetric = controlMetric
        self.treatmentMetric = treatmentMetric
        self.improvement = improvement
        self.pValue = pValue
        self.sampleSize = sampleSize
        self.status = status
    }
}

// MARK: - Comparison Metrics

/// Time period comparison for metrics
public struct PeriodComparison: Sendable {
    public let metric: String
    public let period1Value: Double
    public let period2Value: Double
    public let change: Double // absolute change
    public let changePercent: Double // percentage change
    public let trend: String // "up", "down", "stable"

    public init(
        metric: String,
        period1Value: Double,
        period2Value: Double
    ) {
        self.metric = metric
        self.period1Value = period1Value
        self.period2Value = period2Value
        self.change = period2Value - period1Value
        self.changePercent = period1Value != 0 ? ((period2Value - period1Value) / period1Value) * 100 : 0

        if changePercent > 5 {
            self.trend = "up"
        } else if changePercent < -5 {
            self.trend = "down"
        } else {
            self.trend = "stable"
        }
    }
}

// MARK: - Data Export

/// Exported analytics data in various formats
public struct AnalyticsExport: Sendable {
    public let format: String // "json", "csv"
    public let data: String // serialized data
    public let exportedAt: Int
    public let rowCount: Int

    public init(
        format: String,
        data: String,
        exportedAt: Int = Int(Date().timeIntervalSince1970),
        rowCount: Int
    ) {
        self.format = format
        self.data = data
        self.exportedAt = exportedAt
        self.rowCount = rowCount
    }
}
