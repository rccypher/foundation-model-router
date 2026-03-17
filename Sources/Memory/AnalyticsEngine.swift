//
//  AnalyticsEngine.swift
//  Foundation Model Router
//
//  Calculates metrics and generates insights from analytics data.
//  Part of Milestone E: Analytics Dashboard.
//

import Foundation

/// Calculates metrics and generates insights from analytics data
@globalActor
public actor AnalyticsEngine {
    public static let shared = AnalyticsEngine()

    private weak var memoryStore: MemoryStore?
    private weak var relationshipStore: RelationshipStore?
    private var metricsCache: MetricsSnapshot?
    private var cacheExpiration: Date = Date()
    private let cacheDuration: TimeInterval = 30.0 // seconds

    private init() {}

    // MARK: - Initialization

    /// Initialize with dependencies
    public func initialize(
        memoryStore: MemoryStore,
        relationshipStore: RelationshipStore
    ) {
        self.memoryStore = memoryStore
        self.relationshipStore = relationshipStore
    }

    // MARK: - Approval Rate Metrics

    /// Get approval rate for a timeframe
    public func getApprovalRate(timeframe: TimeInterval = 86400.0) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        guard !events.isEmpty else { return 0.0 }

        let approved = events.filter { $0.action == "approve" }.count
        return Double(approved) / Double(events.count)
    }

    /// Get approval rate by relationship type
    public func getApprovalRateByType(
        type: String,
        timeframe: TimeInterval = 86400.0
    ) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        let typeEvents = events.filter { event in
            if let meta = event.metadata,
               let typeValue = meta["relationship_type"],
               case .string(let typeStr) = typeValue {
                return typeStr == type
            }
            return false
        }

        guard !typeEvents.isEmpty else { return 0.0 }

        let approved = typeEvents.filter { $0.action == "approve" }.count
        return Double(approved) / Double(typeEvents.count)
    }

    /// Get approval rate by extraction method
    public func getApprovalRateByMethod(
        method: String,
        timeframe: TimeInterval = 86400.0
    ) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        let methodEvents = events.filter { event in
            if let meta = event.metadata,
               let methodValue = meta["extraction_method"],
               case .string(let methodStr) = methodValue {
                return methodStr == method
            }
            return false
        }

        guard !methodEvents.isEmpty else { return 0.0 }

        let approved = methodEvents.filter { $0.action == "approve" }.count
        return Double(approved) / Double(methodEvents.count)
    }

    /// Get approval rate by user
    public func getApprovalRateByUser(
        userId: String,
        timeframe: TimeInterval = 86400.0
    ) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        let userEvents = events.filter { event in
            if let meta = event.metadata,
               let userValue = meta["user_id"],
               case .string(let userStr) = userValue {
                return userStr == userId
            }
            return false
        }

        guard !userEvents.isEmpty else { return 0.0 }

        let approved = userEvents.filter { $0.action == "approve" }.count
        return Double(approved) / Double(userEvents.count)
    }

    // MARK: - Trend Analysis

    /// Get trend data for a specific metric over days
    public func getTrendData(
        metric: String,
        days: Int = 7
    ) async throws -> [TrendPoint] {
        var trendPoints: [TrendPoint] = []
        let calendar = Calendar.current

        for dayOffset in 0..<days {
            let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date())!
            let startOfDay = calendar.startOfDay(for: date)
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

            guard let store = memoryStore else { continue }

            let events = try await store.getAnalyticsEvents(
                eventType: "verification",
                since: startOfDay,
                until: endOfDay
            )

            let value: Double
            switch metric {
            case "approval_rate":
                guard !events.isEmpty else { value = 0.0; break }
                let approved = events.filter { $0.action == "approve" }.count
                value = Double(approved) / Double(events.count)

            case "event_count":
                value = Double(events.count)

            case "avg_confidence":
                guard !events.isEmpty else { value = 0.0; break }
                let confidences = events.compactMap { event -> Double? in
                    if let meta = event.metadata,
                       let conf = meta["confidence"],
                       case .double(let confValue) = conf {
                        return confValue
                    }
                    return nil
                }
                value = confidences.isEmpty ? 0.0 : confidences.reduce(0, +) / Double(confidences.count)

            default:
                value = 0.0
            }

            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "MMM d"
            let label = dateFormatter.string(from: date)

            trendPoints.append(TrendPoint(date: date, value: value, label: label))
        }

        return trendPoints.sorted { $0.date < $1.date }
    }

    // MARK: - Top Performers

    /// Get top performing relationships by approval rate
    public func getTopPerformingRelationships(limit: Int = 5) async throws -> [String] {
        guard let store = relationshipStore else { return [] }

        // Get verified relationships with high approval count
        let relationships = try await store.getTopApprovedRelationships(limit: limit)
        return relationships.map { $0.id }
    }

    // MARK: - Insights Generation

    /// Generate actionable insights from analytics data
    public func generateInsights() async throws -> [Insight] {
        var insights: [Insight] = []

        // Approval rate insight
        let approvalRate = try await getApprovalRate(timeframe: 86400.0)
        let approvalTrend = try await getTrendData(metric: "approval_rate", days: 7)

        let approvalTrendDirection = calculateTrendDirection(trendPoints: approvalTrend)
        let approvalInsight = Insight(
            title: "Daily Approval Rate",
            description: "Current approval rate is \(String(format: "%.1f%%", approvalRate * 100))",
            recommendation: approvalRate < 0.7 ? "Consider reviewing low-confidence relationships" : nil,
            metric: approvalRate,
            trend: approvalTrendDirection
        )
        insights.append(approvalInsight)

        // High confidence relationships
        let highConfidenceCount = try await getHighConfidenceCount()
        let highConfidenceInsight = Insight(
            title: "High Confidence Relationships",
            description: "\(highConfidenceCount) relationships have >80% confidence",
            recommendation: "These are good candidates for auto-approval",
            metric: Double(highConfidenceCount),
            trend: "up"
        )
        insights.append(highConfidenceInsight)

        // Verification velocity
        let velocity = try await getVerificationVelocity()
        let velocityTrend = velocity > 10 ? "up" : (velocity < 5 ? "down" : "stable")
        let velocityInsight = Insight(
            title: "Verification Velocity",
            description: "\(String(format: "%.1f", velocity)) relationships verified per day",
            recommendation: velocity < 5 ? "Consider reviewing more relationships daily" : nil,
            metric: velocity,
            trend: velocityTrend
        )
        insights.append(velocityInsight)

        return insights
    }

    // MARK: - Metrics Snapshot

    /// Get complete metrics snapshot
    public func getMetricsSnapshot() async throws -> MetricsSnapshot {
        // Check cache
        if let cached = metricsCache, Date() < cacheExpiration {
            return cached
        }

        guard let store = relationshipStore else {
            return MetricsSnapshot(
                approvalRate: 0,
                pendingCount: 0,
                verifiedCount: 0,
                avgConfidence: 0,
                verificationVelocity: 0
            )
        }

        let approvalRate = try await getApprovalRate(timeframe: 86400.0)
        let pendingCount = try await store.countUnverifiedRelationships()
        let verifiedCount = try await store.countVerifiedRelationships()
        let avgConfidence = try await getAverageConfidence()
        let velocity = try await getVerificationVelocity()
        let topRel = try await getTopPerformingRelationships(limit: 1).first
        let topAccuracy = topRel != nil ? try await getRelationshipAccuracy(topRel!) : nil

        let snapshot = MetricsSnapshot(
            approvalRate: approvalRate,
            pendingCount: pendingCount,
            verifiedCount: verifiedCount,
            avgConfidence: avgConfidence,
            verificationVelocity: velocity,
            topRelationship: topRel,
            topRelationshipAccuracy: topAccuracy
        )

        metricsCache = snapshot
        cacheExpiration = Date().addingTimeInterval(cacheDuration)

        return snapshot
    }

    // MARK: - Private Helper Methods

    private func getHighConfidenceCount() async throws -> Int {
        guard let store = relationshipStore else { return 0 }
        return try await store.countHighConfidenceRelationships()
    }

    private func getVerificationVelocity() async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        // Events from last 24 hours
        let recentEvents = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -86400.0)
        )

        return Double(recentEvents.count)
    }

    private func getAverageConfidence() async throws -> Double {
        guard let store = relationshipStore else { return 0.0 }
        return try await store.getAverageConfidence()
    }

    private func getRelationshipAccuracy(_ relationshipId: String) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            relationshipId: relationshipId
        )

        guard !events.isEmpty else { return 0.0 }

        let approved = events.filter { $0.action == "approve" }.count
        return Double(approved) / Double(events.count)
    }

    private func calculateTrendDirection(trendPoints: [TrendPoint]) -> String {
        guard trendPoints.count >= 2 else { return "stable" }

        let oldValue = trendPoints.first?.value ?? 0
        let newValue = trendPoints.last?.value ?? 0

        let change = newValue - oldValue
        if change > 0.05 {
            return "up"
        } else if change < -0.05 {
            return "down"
        } else {
            return "stable"
        }
    }

    // MARK: - Predictive Analytics

    /// Forecast metric values for next 7 days
    public func getPredictiveMetrics(
        metric: String,
        days: Int = 7
    ) async throws -> PredictiveMetrics {
        let historicalData = try await getTrendData(metric: metric, days: 7)
        guard !historicalData.isEmpty else {
            return PredictiveMetrics(
                metric: metric,
                currentValue: 0.0,
                forecastedValues: [],
                confidence: 0.0,
                trend: "stable"
            )
        }

        // Simple linear regression for forecast
        var sumX: Double = 0
        var sumY: Double = 0
        var sumXY: Double = 0
        var sumX2: Double = 0

        for (index, point) in historicalData.enumerated() {
            let x = Double(index)
            let y = point.value
            sumX += x
            sumY += y
            sumXY += x * y
            sumX2 += x * x
        }

        let n = Double(historicalData.count)
        let slope = (n * sumXY - sumX * sumY) / (n * sumX2 - sumX * sumX)
        let intercept = (sumY - slope * sumX) / n

        var forecastPoints: [TrendPoint] = []
        var forecastedValues: [Double] = []

        for dayOffset in 1...days {
            let predictedValue = intercept + slope * Double(dayOffset)
            let normalizedValue = max(0.0, min(1.0, predictedValue)) // Clamp between 0 and 1
            forecastedValues.append(normalizedValue)

            let calendar = Calendar.current
            let date = calendar.date(byAdding: .day, value: dayOffset, to: Date())!
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "MMM d"
            let label = dateFormatter.string(from: date)

            forecastPoints.append(TrendPoint(date: date, value: normalizedValue, label: label))
        }

        let currentValue = historicalData.last?.value ?? 0.0
        let confidenceScore = min(0.95, 0.7 + Double(historicalData.count) * 0.05)
        let trendDir = slope > 0.05 ? "up" : (slope < -0.05 ? "down" : "stable")

        return PredictiveMetrics(
            metric: metric,
            currentValue: currentValue,
            forecastedValues: forecastPoints,
            confidence: confidenceScore,
            trend: trendDir
        )
    }

    // MARK: - Anomaly Detection

    /// Detect anomalies in approval rate
    public func detectAnomalies(metric: String = "approval_rate") async throws -> [AnomalyDetection] {
        let trendData = try await getTrendData(metric: metric, days: 14)
        guard trendData.count >= 5 else { return [] }

        var anomalies: [AnomalyDetection] = []

        // Calculate mean and standard deviation
        let mean = trendData.map { $0.value }.reduce(0, +) / Double(trendData.count)
        let variance = trendData.map { pow($0.value - mean, 2) }.reduce(0, +) / Double(trendData.count)
        let stdDev = sqrt(variance)

        // Check for values > 2 standard deviations from mean
        for point in trendData {
            let zScore = abs((point.value - mean) / max(stdDev, 0.01))
            if zScore > 2.0 {
                let deviation = ((point.value - mean) / max(mean, 0.01)) * 100
                let severity = zScore > 3.0 ? "high" : "medium"
                let description = "Approval rate \(severity == "high" ? "significantly" : "moderately") \(point.value > mean ? "above" : "below") baseline"

                anomalies.append(AnomalyDetection(
                    timestamp: Int(point.date.timeIntervalSince1970),
                    metric: metric,
                    expectedValue: mean,
                    actualValue: point.value,
                    deviation: deviation,
                    severity: severity,
                    description: description
                ))
            }
        }

        return anomalies
    }

    // MARK: - User Segmentation

    /// Get approval rate for specific user segment
    public func getApprovalRateForSegment(
        criteria: [String: String],
        timeframe: TimeInterval = 86400.0
    ) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        let filtered = events.filter { event in
            guard let meta = event.metadata else { return false }
            for (key, value) in criteria {
                if let metaValue = meta[key], case .string(let metaStr) = metaValue {
                    if metaStr != value { return false }
                } else {
                    return false
                }
            }
            return true
        }

        guard !filtered.isEmpty else { return 0.0 }
        let approved = filtered.filter { $0.action == "approve" }.count
        return Double(approved) / Double(filtered.count)
    }

    // MARK: - Period Comparison

    /// Compare metrics between two time periods
    public func comparePeriods(
        metric: String,
        period1Days: Int = 7,
        period2Days: Int = 7
    ) async throws -> PeriodComparison {
        let calendar = Calendar.current

        // Period 2: Recent (most recent N days)
        let period2End = Date()
        let period2Start = calendar.date(byAdding: .day, value: -period2Days, to: period2End)!

        // Period 1: Previous (N days before period 2)
        let period1End = period2Start
        let period1Start = calendar.date(byAdding: .day, value: -period1Days, to: period1End)!

        guard let store = memoryStore else {
            return PeriodComparison(metric: metric, period1Value: 0.0, period2Value: 0.0)
        }

        let period1Events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: period1Start,
            until: period1End
        )

        let period2Events = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: period2Start,
            until: period2End
        )

        var period1Value: Double = 0.0
        var period2Value: Double = 0.0

        switch metric {
        case "approval_rate":
            guard !period1Events.isEmpty else { period1Value = 0.0; break }
            let p1Approved = period1Events.filter { $0.action == "approve" }.count
            period1Value = Double(p1Approved) / Double(period1Events.count)

            guard !period2Events.isEmpty else { period2Value = 0.0; break }
            let p2Approved = period2Events.filter { $0.action == "approve" }.count
            period2Value = Double(p2Approved) / Double(period2Events.count)

        case "event_count":
            period1Value = Double(period1Events.count)
            period2Value = Double(period2Events.count)

        default:
            period1Value = 0.0
            period2Value = 0.0
        }

        return PeriodComparison(metric: metric, period1Value: period1Value, period2Value: period2Value)
    }
}
