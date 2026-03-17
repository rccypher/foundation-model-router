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
}
