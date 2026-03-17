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
}
