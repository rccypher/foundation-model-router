//
//  RecommendationEngine.swift
//  Foundation Model Router
//
//  Advanced recommendation engine for ML-driven relationship validation.
//  Provides prioritized recommendations and automated workflows.
//  Part of Milestone C: ML Training Integration.
//

import Foundation

/// Advanced recommendation engine for relationship validation
@globalActor
public actor RecommendationEngine {
    public static let shared = RecommendationEngine()

    private weak var memoryStore: MemoryStore?
    private weak var confidenceAdjuster: ConfidenceAdjuster?
    private weak var metricsCalculator: MetricsCalculator?

    private init() {}

    // MARK: - Initialization

    public func initialize(
        memoryStore: MemoryStore,
        confidenceAdjuster: ConfidenceAdjuster,
        metricsCalculator: MetricsCalculator
    ) {
        self.memoryStore = memoryStore
        self.confidenceAdjuster = confidenceAdjuster
        self.metricsCalculator = metricsCalculator
    }

    // MARK: - Recommendation Generation

    /// Generate comprehensive recommendations for verification workflow
    public func generateRecommendations(limit: Int = 20) async throws -> [Recommendation] {
        guard let store = memoryStore else { return [] }

        let allFeedback = try await store.getAllVerificationFeedback()
        let methods = Set(allFeedback.map { $0.extractionMethod })

        var recommendations: [Recommendation] = []

        // 1. Low-performing methods
        for method in methods {
            let methodFeedback = allFeedback.filter { $0.extractionMethod == method }
            guard !methodFeedback.isEmpty else { continue }

            let approvalRate = Double(methodFeedback.filter { $0.action == "approve" }.count) / Double(methodFeedback.count)
            if approvalRate < 0.5 {
                recommendations.append(Recommendation(
                    id: UUID().uuidString,
                    type: .methodOptimization,
                    priority: .high,
                    title: "Optimize \(method)",
                    description: "Method '\(method)' has low approval rate (\(String(format: "%.1f%%", approvalRate * 100))). Consider model retraining.",
                    actionItems: [
                        "Review recent rejections from \(method)",
                        "Analyze extraction patterns",
                        "Consider parameter tuning"
                    ],
                    estimatedImpact: "Could improve accuracy by 5-10%",
                    confidence: 0.8,
                    timestamp: Int(Date().timeIntervalSince1970)
                ))
            }
        }

        // 2. Confidence score calibration
        if !allFeedback.isEmpty {
            let avgConfidenceOverestimate = allFeedback.map { $0.oldConfidence - (($0.action == "approve") ? 0 : 0.2) }.reduce(0, +) / Double(allFeedback.count)
            if avgConfidenceOverestimate > 0.1 {
                recommendations.append(Recommendation(
                    id: UUID().uuidString,
                    type: .confidenceCalibration,
                    priority: .medium,
                    title: "Recalibrate Confidence Scores",
                    description: "Confidence scores appear overestimated by ~\(String(format: "%.1f%%", avgConfidenceOverestimate * 100))",
                    actionItems: [
                        "Analyze confidence distribution",
                        "Apply calibration formula",
                        "Validate on test set"
                    ],
                    estimatedImpact: "Better alignment with actual accuracy",
                    confidence: 0.75,
                    timestamp: Int(Date().timeIntervalSince1970)
                ))
            }
        }

        // 3. High-confidence rejections (quality issues)
        let rejectedHighConfidence = allFeedback.filter { $0.action == "reject" && $0.oldConfidence > 0.75 }
        if !rejectedHighConfidence.isEmpty {
            recommendations.append(Recommendation(
                id: UUID().uuidString,
                type: .qualityImprovement,
                priority: .high,
                title: "Investigate High-Confidence Rejections",
                description: "Found \(rejectedHighConfidence.count) cases with high confidence scores rejected by users",
                actionItems: [
                    "Analyze rejection patterns",
                    "Identify systematic issues",
                    "Review feature engineering"
                ],
                estimatedImpact: "Prevent future misclassifications",
                confidence: 0.85,
                timestamp: Int(Date().timeIntervalSince1970)
            ))
        }

        // Sort by priority and return limited set
        return recommendations.sorted { $0.priority.rawValue > $1.priority.rawValue }
            .prefix(limit)
            .map { $0 }
    }

    /// Generate prioritized action items for verification
    public func generateActionPlan(maxActions: Int = 10) async throws -> ActionPlan {
        let recommendations = try await generateRecommendations(limit: 50)

        var actions: [ActionItem] = []
        var completedActions: [ActionItem] = []

        for rec in recommendations {
            for (index, actionText) in rec.actionItems.enumerated() {
                let action = ActionItem(
                    id: UUID().uuidString,
                    recommendationId: rec.id,
                    title: actionText,
                    priority: rec.priority,
                    estimatedDuration: estimateDuration(for: rec.type),
                    status: .pending,
                    createdAt: Int(Date().timeIntervalSince1970),
                    completedAt: nil
                )
                actions.append(action)
            }
        }

        return ActionPlan(
            id: UUID().uuidString,
            actionItems: Array(actions.prefix(maxActions)),
            completedActions: completedActions,
            totalEstimatedDuration: actions.prefix(maxActions).map { $0.estimatedDuration }.reduce(0, +),
            createdAt: Int(Date().timeIntervalSince1970)
        )
    }

    // MARK: - Smart Filtering

    /// Get recommendations for specific extraction method
    public func getRecommendationsForMethod(_ method: String) async throws -> [Recommendation] {
        let recommendations = try await generateRecommendations(limit: 100)
        return recommendations.filter { rec in
            rec.description.lowercased().contains(method.lowercased())
        }
    }

    /// Get high-priority recommendations
    public func getHighPriorityRecommendations() async throws -> [Recommendation] {
        let recommendations = try await generateRecommendations(limit: 100)
        return recommendations.filter { $0.priority == .high }
    }

    // MARK: - Predictive Insights

    /// Generate insight about future performance
    public func generatePerformanceInsight() async throws -> PerformanceInsight {
        guard let store = memoryStore else {
            return PerformanceInsight(
                trend: .stable,
                confidence: 0.5,
                predictedAccuracy: 0.5,
                recommendation: "Insufficient data"
            )
        }

        let allFeedback = try await store.getAllVerificationFeedback()
        guard !allFeedback.isEmpty else {
            return PerformanceInsight(
                trend: .stable,
                confidence: 0.3,
                predictedAccuracy: 0.5,
                recommendation: "No historical data available"
            )
        }

        // Calculate trend
        let recent = allFeedback.filter { feedback in
            let age = Int(Date().timeIntervalSince1970) - feedback.timestamp
            return age < 86400 * 7 // Last 7 days
        }

        let older = allFeedback.filter { feedback in
            let age = Int(Date().timeIntervalSince1970) - feedback.timestamp
            return age >= 86400 * 7 && age < 86400 * 14
        }

        let recentApprovalRate = recent.isEmpty ? 0.5 : Double(recent.filter { $0.action == "approve" }.count) / Double(recent.count)
        let olderApprovalRate = older.isEmpty ? 0.5 : Double(older.filter { $0.action == "approve" }.count) / Double(older.count)

        let trend: PerformanceInsight.Trend
        if recentApprovalRate > olderApprovalRate + 0.1 {
            trend = .improving
        } else if recentApprovalRate < olderApprovalRate - 0.1 {
            trend = .declining
        } else {
            trend = .stable
        }

        // Estimate confidence based on data quantity
        let confidence = min(0.95, Double(recent.count) / 100.0)

        return PerformanceInsight(
            trend: trend,
            confidence: confidence,
            predictedAccuracy: recentApprovalRate,
            recommendation: recommendationForTrend(trend, currentAccuracy: recentApprovalRate)
        )
    }

    // MARK: - Private Helpers

    private func estimateDuration(for type: Recommendation.RecommendationType) -> Int {
        switch type {
        case .methodOptimization:
            return 120 // 2 hours
        case .confidenceCalibration:
            return 90 // 1.5 hours
        case .qualityImprovement:
            return 180 // 3 hours
        case .dataReview:
            return 60 // 1 hour
        }
    }

    private func recommendationForTrend(_ trend: PerformanceInsight.Trend, currentAccuracy: Double) -> String {
        switch trend {
        case .improving:
            return "Performance is improving. Continue current validation practices."
        case .declining:
            return "Performance is declining. Review recent changes and consider model retraining."
        case .stable:
            return currentAccuracy > 0.75 ? "Performance is stable and good. Monitor for changes." : "Performance is stable but below target. Consider optimization."
        }
    }
}

// MARK: - Data Models

public struct Recommendation: Identifiable, Sendable {
    public enum RecommendationType: String, Sendable {
        case methodOptimization
        case confidenceCalibration
        case qualityImprovement
        case dataReview
    }

    public enum Priority: Int, Sendable {
        case low = 1
        case medium = 2
        case high = 3
    }

    public let id: String
    public let type: RecommendationType
    public let priority: Priority
    public let title: String
    public let description: String
    public let actionItems: [String]
    public let estimatedImpact: String
    public let confidence: Double
    public let timestamp: Int
}

public struct ActionItem: Identifiable, Sendable {
    public enum Status: String, Sendable {
        case pending
        case inProgress
        case completed
        case skipped
    }

    public enum Priority: Int, Sendable {
        case low = 1
        case medium = 2
        case high = 3
    }

    public let id: String
    public let recommendationId: String
    public let title: String
    public let priority: Priority
    public let estimatedDuration: Int // minutes
    public let status: Status
    public let createdAt: Int
    public let completedAt: Int?
}

public struct ActionPlan: Identifiable, Sendable {
    public let id: String
    public let actionItems: [ActionItem]
    public let completedActions: [ActionItem]
    public let totalEstimatedDuration: Int
    public let createdAt: Int

    public var completionRate: Double {
        let total = actionItems.count + completedActions.count
        guard total > 0 else { return 0 }
        return Double(completedActions.count) / Double(total)
    }
}

public struct PerformanceInsight: Sendable {
    public enum Trend: String, Sendable {
        case improving
        case stable
        case declining
    }

    public let trend: Trend
    public let confidence: Double
    public let predictedAccuracy: Double
    public let recommendation: String
}
