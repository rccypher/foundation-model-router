//
//  MetricsCalculator.swift
//  Foundation Model Router
//
//  Specialized metrics calculations for analytics.
//  Part of Milestone E: Analytics Dashboard.
//

import Foundation

/// Specialized metrics calculator for advanced analytics
@globalActor
public actor MetricsCalculator {
    public static let shared = MetricsCalculator()

    private weak var memoryStore: MemoryStore?
    private weak var relationshipStore: RelationshipStore?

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

    // MARK: - Confidence Metrics

    /// Calculate confidence improvement over time
    public func calculateConfidenceImprovement(days: Int = 7) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let calendar = Calendar.current
        let oldStartDate = calendar.date(byAdding: .day, value: -days * 2, to: Date())!
        let oldEndDate = calendar.date(byAdding: .day, value: -days, to: Date())!
        let newStartDate = oldEndDate
        let newEndDate = Date()

        let oldEvents = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: oldStartDate,
            until: oldEndDate
        )

        let newEvents = try await store.getAnalyticsEvents(
            eventType: "verification",
            since: newStartDate,
            until: newEndDate
        )

        let oldConfidences = extractConfidences(from: oldEvents)
        let newConfidences = extractConfidences(from: newEvents)

        guard !oldConfidences.isEmpty && !newConfidences.isEmpty else { return 0.0 }

        let oldAvg = oldConfidences.reduce(0, +) / Double(oldConfidences.count)
        let newAvg = newConfidences.reduce(0, +) / Double(newConfidences.count)

        return (newAvg - oldAvg) / oldAvg * 100.0 // percentage change
    }

    /// Get user accuracy rates
    public func getUserAccuracyRates() async throws -> [String: Double] {
        guard let store = memoryStore else { return [:] }

        let events = try await store.getAnalyticsEvents(eventType: "verification")

        var accuracyByUser: [String: (approved: Int, total: Int)] = [:]

        for event in events {
            guard let meta = event.metadata,
                  let userValue = meta["user_id"],
                  case .string(let userId) = userValue else {
                continue
            }

            var stats = accuracyByUser[userId] ?? (0, 0)
            stats.total += 1
            if event.action == "approve" {
                stats.approved += 1
            }
            accuracyByUser[userId] = stats
        }

        var result: [String: Double] = [:]
        for (userId, stats) in accuracyByUser {
            result[userId] = Double(stats.approved) / Double(stats.total)
        }
        return result
    }

    /// Get system performance metrics
    public func getSystemPerformanceMetrics() async throws -> PerformanceMetrics {
        guard let store = memoryStore else {
            return PerformanceMetrics(
                dashboardRenderTime: 0,
                dataProcessingTime: 0,
                queryLatency: 0,
                eventBufferSize: 0,
                eventFlushFrequency: 10,
                memoryUsage: 0
            )
        }

        let startTime = Date()

        // Get event buffer size from collector
        let bufferSize = await AnalyticsCollector.shared.getBufferSize()

        // Measure query latency
        let queryStart = Date()
        _ = try await store.getAnalyticsEvents(eventType: "verification")
        let queryLatency = Int(Date().timeIntervalSince(queryStart) * 1000)

        let processingTime = Int(Date().timeIntervalSince(startTime) * 1000)

        return PerformanceMetrics(
            dashboardRenderTime: 200, // typical value, would be measured in UI layer
            dataProcessingTime: processingTime,
            queryLatency: queryLatency,
            eventBufferSize: bufferSize,
            eventFlushFrequency: 10,
            memoryUsage: 0 // would require system metrics
        )
    }

    /// Predict high quality relationships using heuristics
    public func predictHighQualityRelationships(limit: Int = 10) async throws -> [String] {
        guard let store = relationshipStore else { return [] }

        // Get relationships with high confidence and approval rate
        let events = try await memoryStore?.getAnalyticsEvents(eventType: "verification") ?? []

        var approvalCountByRelationship: [String: (approved: Int, total: Int)] = [:]

        for event in events {
            guard let relId = event.relationshipId else { continue }

            var stats = approvalCountByRelationship[relId] ?? (0, 0)
            stats.total += 1
            if event.action == "approve" {
                stats.approved += 1
            }
            approvalCountByRelationship[relId] = stats
        }

        // Score relationships by approval rate and frequency
        let scored = approvalCountByRelationship.map { relId, stats -> (id: String, score: Double) in
            let approvalRate = Double(stats.approved) / Double(stats.total)
            let frequency = Double(stats.total)
            let score = approvalRate * 0.8 + (min(frequency, 10) / 10) * 0.2
            return (id: relId, score: score)
        }

        return scored
            .filter { $0.score >= 0.7 }
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map { $0.id }
    }

    /// Get extraction method effectiveness
    public func getExtractionMethodEffectiveness() async throws -> [String: Double] {
        guard let store = memoryStore else { return [:] }

        let events = try await store.getAnalyticsEvents(eventType: "performance")

        var effectiveness: [String: (successful: Int, total: Int)] = [:]

        for event in events {
            guard let meta = event.metadata,
                  let successValue = meta["success"],
                  case .bool(let success) = successValue,
                  let method = event.action else {
                continue
            }

            var stats = effectiveness[method] ?? (0, 0)
            stats.total += 1
            if success {
                stats.successful += 1
            }
            effectiveness[method] = stats
        }

        var result: [String: Double] = [:]
        for (method, stats) in effectiveness {
            result[method] = Double(stats.successful) / Double(stats.total)
        }
        return result
    }

    /// Get relationship type distribution
    public func getRelationshipTypeDistribution() async throws -> [String: Int] {
        guard let store = relationshipStore else { return [:] }
        return try await store.getRelationshipTypeDistribution()
    }

    // MARK: - Goal Management

    /// Check goal status and update (async method for consistency)
    public func checkGoalStatus(
        goal: AnalyticsGoal,
        currentValue: Double
    ) async throws -> AnalyticsGoal {
        let timeRemaining = goal.deadline - Int(Date().timeIntervalSince1970)
        let progressPercent = (currentValue / goal.targetValue) * 100

        var status = goal.status
        if currentValue >= goal.targetValue {
            status = "completed"
        } else if timeRemaining <= 0 {
            status = "failed"
        } else if progressPercent < (Double(goal.deadline - Int(Date().timeIntervalSince1970)) / Double(goal.deadline - goal.createdAt)) * 100 {
            status = "at_risk"
        } else {
            status = "on_track"
        }

        return AnalyticsGoal(
            id: goal.id,
            name: goal.name,
            metric: goal.metric,
            targetValue: goal.targetValue,
            currentValue: currentValue,
            deadline: goal.deadline,
            createdAt: goal.createdAt,
            status: status
        )
    }

    // MARK: - Alert Checking

    /// Check if alert threshold is breached (async method for consistency)
    public func checkAlertThreshold(
        alert: AnalyticsAlert,
        currentValue: Double
    ) async throws -> Bool {
        guard alert.enabled else { return false }

        switch alert.condition {
        case "greater_than":
            return currentValue > alert.threshold
        case "less_than":
            return currentValue < alert.threshold
        case "equals":
            return currentValue == alert.threshold
        default:
            return false
        }
    }

    // MARK: - A/B Test Analysis

    /// Calculate statistical significance of A/B test (async method for consistency)
    public func analyzeABTest(
        controlMetrics: [Double],
        treatmentMetrics: [Double]
    ) async throws -> ABTestMetrics {
        let controlMean = controlMetrics.isEmpty ? 0.0 : controlMetrics.reduce(0, +) / Double(controlMetrics.count)
        let treatmentMean = treatmentMetrics.isEmpty ? 0.0 : treatmentMetrics.reduce(0, +) / Double(treatmentMetrics.count)

        let improvement = controlMean != 0 ? ((treatmentMean - controlMean) / controlMean) * 100 : 0

        // Simplified t-test p-value calculation
        let controlVar = controlMetrics.map { pow($0 - controlMean, 2) }.reduce(0, +) / Double(max(controlMetrics.count - 1, 1))
        let treatmentVar = treatmentMetrics.map { pow($0 - treatmentMean, 2) }.reduce(0, +) / Double(max(treatmentMetrics.count - 1, 1))

        let pooledStdErr = sqrt(controlVar / Double(controlMetrics.count) + treatmentVar / Double(treatmentMetrics.count))
        let tStatistic = pooledStdErr != 0 ? (treatmentMean - controlMean) / pooledStdErr : 0

        // Approximate p-value (simplified)
        let pValue = 2.0 * (1.0 - normalCDF(abs(tStatistic)))

        let sampleSize = controlMetrics.count + treatmentMetrics.count
        let status = pValue < 0.05 ? "completed" : "running"

        return ABTestMetrics(
            name: "A/B Test Analysis",
            controlMetric: controlMean,
            treatmentMetric: treatmentMean,
            improvement: improvement,
            pValue: pValue,
            sampleSize: sampleSize,
            status: status
        )
    }

    // MARK: - Data Export

    /// Export analytics events as JSON
    public func exportEventsAsJSON(
        eventType: String? = nil,
        limit: Int = 1000
    ) async throws -> AnalyticsExport {
        guard let store = memoryStore else {
            return AnalyticsExport(format: "json", data: "[]", rowCount: 0)
        }

        let events = try await store.getAnalyticsEvents(eventType: eventType ?? "verification")
        let limitedEvents = Array(events.prefix(limit))

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970

        let jsonData = try encoder.encode(limitedEvents)
        let jsonString = String(data: jsonData, encoding: .utf8) ?? "[]"

        return AnalyticsExport(
            format: "json",
            data: jsonString,
            rowCount: limitedEvents.count
        )
    }

    /// Export analytics events as CSV
    public func exportEventsAsCSV(
        eventType: String? = nil,
        limit: Int = 1000
    ) async throws -> AnalyticsExport {
        guard let store = memoryStore else {
            return AnalyticsExport(format: "csv", data: "", rowCount: 0)
        }

        let events = try await store.getAnalyticsEvents(eventType: eventType ?? "verification")
        let limitedEvents = Array(events.prefix(limit))

        var csv = "id,eventType,relationshipId,action,timestamp\n"

        for event in limitedEvents {
            let relationshipId = event.relationshipId ?? ""
            let action = event.action ?? ""
            csv += "\"\(event.id)\",\"\(event.eventType)\",\"\(relationshipId)\",\"\(action)\",\(event.timestamp)\n"
        }

        return AnalyticsExport(
            format: "csv",
            data: csv,
            rowCount: limitedEvents.count
        )
    }

    // MARK: - Data Retention

    /// Delete analytics events older than specified days
    public func deleteOldAnalyticsEvents(olderThanDays: Int = 90) async throws -> Int {
        guard let store = memoryStore else { return 0 }

        let cutoffDate = Date(timeIntervalSinceNow: -TimeInterval(olderThanDays * 86400))
        let cutoffTimestamp = Int(cutoffDate.timeIntervalSince1970)

        let events = try await store.getAnalyticsEvents(eventType: "verification")
        let oldEvents = events.filter { $0.timestamp < cutoffTimestamp }

        for event in oldEvents {
            try? await store.deleteAnalyticsEvent(event.id)
        }

        return oldEvents.count
    }

    // MARK: - Private Helpers

    private func extractConfidences(from events: [AnalyticsEvent]) -> [Double] {
        return events.compactMap { event in
            if let meta = event.metadata,
               let confValue = meta["confidence"],
               case .double(let confidence) = confValue {
                return confidence
            }
            return nil
        }
    }

    private func normalCDF(_ x: Double) -> Double {
        // Approximation of normal cumulative distribution function
        let a1 = 0.254829592
        let a2 = -0.284496736
        let a3 = 1.421413741
        let a4 = -1.453152027
        let a5 = 1.061405429
        let p = 0.3275911

        let sign = x < 0 ? -1.0 : 1.0
        let absX = abs(x)

        let t = 1.0 / (1.0 + p * absX)
        let y = 1.0 - (((((a5 * t + a4) * t) + a3) * t + a2) * t + a1) * t * exp(-absX * absX)

        return 0.5 * (1.0 + sign * y)
    }
}
