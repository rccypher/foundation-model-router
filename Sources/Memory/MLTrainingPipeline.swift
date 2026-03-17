//
//  MLTrainingPipeline.swift
//  Foundation Model Router
//
//  ML training pipeline with feedback processing, metrics calculation, and model optimization.
//  Part of Milestone C: ML Training Integration.
//

import Foundation
import GRDB

/// Comprehensive ML training pipeline with batch processing and advanced analytics
@globalActor
public actor MLTrainingPipeline {
    public static let shared = MLTrainingPipeline()

    private weak var memoryStore: MemoryStore?
    private weak var metricsCalculator: MetricsCalculator?

    private var feedbackBuffer: [VerificationFeedback] = []
    private var processingInProgress = false
    private let feedbackLock = NSLock()
    private var batchSize = 100
    private var lastProcessedTimestamp: Int = 0

    private init() {}

    // MARK: - Initialization

    /// Initialize with dependencies
    public func initialize(
        memoryStore: MemoryStore,
        metricsCalculator: MetricsCalculator
    ) {
        self.memoryStore = memoryStore
        self.metricsCalculator = metricsCalculator
    }

    // MARK: - Feedback Collection

    /// Add feedback to processing buffer with validation
    public func addFeedback(
        relationshipId: String,
        action: String,
        oldConfidence: Double,
        newConfidence: Double,
        extractionMethod: String,
        relationshipType: String,
        userNote: String? = nil
    ) async throws {
        // Validate inputs
        guard !relationshipId.isEmpty else {
            throw MLTrainingError.invalidInput("relationshipId cannot be empty")
        }
        guard validateConfidence(oldConfidence) && validateConfidence(newConfidence) else {
            throw MLTrainingError.invalidInput("Confidence must be between 0.0 and 1.0")
        }
        guard ["approve", "reject", "correct"].contains(action) else {
            throw MLTrainingError.invalidInput("action must be approve, reject, or correct")
        }

        let feedback = VerificationFeedback(
            id: UUID().uuidString,
            relationshipId: relationshipId,
            action: action,
            oldConfidence: oldConfidence,
            newConfidence: newConfidence,
            extractionMethod: extractionMethod,
            relationshipType: relationshipType,
            timestamp: Int(Date().timeIntervalSince1970),
            userNote: userNote
        )

        feedbackLock.lock()
        feedbackBuffer.append(feedback)
        let shouldProcess = feedbackBuffer.count >= batchSize
        feedbackLock.unlock()

        if shouldProcess {
            try await processBatch()
        }
    }

    /// Process accumulated feedback in batch with progress tracking
    public func processBatch() async throws -> BatchProcessingResult {
        guard !processingInProgress else {
            throw MLTrainingError.processingInProgress
        }

        processingInProgress = true
        defer { processingInProgress = false }

        feedbackLock.lock()
        let batch = Array(feedbackBuffer)
        feedbackBuffer.removeAll()
        feedbackLock.unlock()

        guard !batch.isEmpty else {
            return BatchProcessingResult(processedCount: 0, successCount: 0, duration: 0)
        }

        let startTime = Date()
        var successCount = 0

        for feedback in batch {
            do {
                try await memoryStore?.insertVerificationFeedback(feedback)
                successCount += 1
            } catch {
                // Log error but continue processing
                NSLog("Failed to process feedback \(feedback.id): \(error)")
            }
        }

        let duration = Int(Date().timeIntervalSince(startTime) * 1000)
        lastProcessedTimestamp = Int(Date().timeIntervalSince1970)

        return BatchProcessingResult(
            processedCount: batch.count,
            successCount: successCount,
            duration: duration
        )
    }

    /// Force flush all pending feedback
    public func flushPending() async throws -> BatchProcessingResult {
        return try await processBatch()
    }

    // MARK: - Metrics Calculation

    /// Calculate comprehensive training metrics
    public func calculateTrainingMetrics(days: Int = 7) async throws -> TrainingMetrics {
        guard let store = memoryStore else {
            return TrainingMetrics.empty()
        }

        let calendar = Calendar.current
        let cutoffDate = calendar.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let cutoffTimestamp = Int(cutoffDate.timeIntervalSince1970)

        // Get all feedback for the period
        let allFeedback = try await store.getAllVerificationFeedback()
        let feedbackInPeriod = allFeedback.filter { $0.timestamp >= cutoffTimestamp }

        guard !feedbackInPeriod.isEmpty else {
            return TrainingMetrics.empty()
        }

        // Calculate metrics
        let approveCount = feedbackInPeriod.filter { $0.action == "approve" }.count
        let rejectCount = feedbackInPeriod.filter { $0.action == "reject" }.count
        let correctCount = feedbackInPeriod.filter { $0.action == "correct" }.count
        let totalFeedback = feedbackInPeriod.count

        let approvalRate = Double(approveCount) / Double(totalFeedback)
        let avgOldConfidence = feedbackInPeriod.map { $0.oldConfidence }.reduce(0, +) / Double(totalFeedback)
        let avgNewConfidence = feedbackInPeriod.map { $0.newConfidence }.reduce(0, +) / Double(totalFeedback)
        let confidenceImprovement = avgNewConfidence - avgOldConfidence

        // Group by extraction method
        var methodMetrics: [String: MethodMetrics] = [:]
        for feedback in feedbackInPeriod {
            let method = feedback.extractionMethod
            var metric = methodMetrics[method] ?? MethodMetrics(
                method: method,
                totalCount: 0,
                approvalRate: 0,
                avgConfidence: 0
            )
            metric.totalCount += 1
            methodMetrics[method] = metric
        }

        // Calculate approval rates per method
        for feedback in feedbackInPeriod {
            let method = feedback.extractionMethod
            if feedback.action == "approve", var metric = methodMetrics[method] {
                metric.approvalRate += 1.0 / Double(metric.totalCount)
                methodMetrics[method] = metric
            }
        }

        // Calculate avg confidence per method
        var confidenceByMethod: [String: [Double]] = [:]
        for feedback in feedbackInPeriod {
            let method = feedback.extractionMethod
            if confidenceByMethod[method] == nil {
                confidenceByMethod[method] = []
            }
            confidenceByMethod[method]?.append(feedback.newConfidence)
        }

        for (method, confidences) in confidenceByMethod {
            if var metric = methodMetrics[method], !confidences.isEmpty {
                metric.avgConfidence = confidences.reduce(0, +) / Double(confidences.count)
                methodMetrics[method] = metric
            }
        }

        return TrainingMetrics(
            totalFeedback: totalFeedback,
            approveCount: approveCount,
            rejectCount: rejectCount,
            correctCount: correctCount,
            approvalRate: approvalRate,
            avgOldConfidence: avgOldConfidence,
            avgNewConfidence: avgNewConfidence,
            confidenceImprovement: confidenceImprovement,
            methodMetrics: Array(methodMetrics.values),
            period: days
        )
    }

    // MARK: - Rolling Window Metrics

    /// Calculate metrics for rolling window (7-day, 30-day, 90-day)
    public func calculateRollingWindowMetrics() async throws -> RollingWindowMetrics {
        let metrics7 = try await calculateTrainingMetrics(days: 7)
        let metrics30 = try await calculateTrainingMetrics(days: 30)
        let metrics90 = try await calculateTrainingMetrics(days: 90)

        return RollingWindowMetrics(
            window7Day: metrics7,
            window30Day: metrics30,
            window90Day: metrics90
        )
    }

    // MARK: - Export Functionality

    /// Export training metrics to CSV format
    public func exportMetricsToCSV(days: Int = 7) async throws -> String {
        let metrics = try await calculateTrainingMetrics(days: days)

        var csv = "Metric,Value\n"
        csv += "Total Feedback,\(metrics.totalFeedback)\n"
        csv += "Approvals,\(metrics.approveCount)\n"
        csv += "Rejections,\(metrics.rejectCount)\n"
        csv += "Corrections,\(metrics.correctCount)\n"
        csv += "Approval Rate,\(String(format: "%.2f%%", metrics.approvalRate * 100))\n"
        csv += "Avg Old Confidence,\(String(format: "%.4f", metrics.avgOldConfidence))\n"
        csv += "Avg New Confidence,\(String(format: "%.4f", metrics.avgNewConfidence))\n"
        csv += "Confidence Improvement,\(String(format: "%.4f", metrics.confidenceImprovement))\n"
        csv += "\n"

        csv += "Extraction Method,Total,Approval Rate,Avg Confidence\n"
        for method in metrics.methodMetrics {
            csv += "\(method.method),\(method.totalCount),\(String(format: "%.2f%%", method.approvalRate * 100)),\(String(format: "%.4f", method.avgConfidence))\n"
        }

        return csv
    }

    /// Export raw feedback data to CSV
    public func exportFeedbackToCSV(days: Int = 7) async throws -> String {
        guard let store = memoryStore else { return "" }

        let calendar = Calendar.current
        let cutoffDate = calendar.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let cutoffTimestamp = Int(cutoffDate.timeIntervalSince1970)

        let allFeedback = try await store.getAllVerificationFeedback()
        let feedbackInPeriod = allFeedback.filter { $0.timestamp >= cutoffTimestamp }

        var csv = "ID,Relationship ID,Action,Old Confidence,New Confidence,Extraction Method,Relationship Type,Timestamp,User Note\n"
        for feedback in feedbackInPeriod.sorted(by: { $0.timestamp > $1.timestamp }) {
            let timestamp = Date(timeIntervalSince1970: TimeInterval(feedback.timestamp)).ISO8601Format()
            let note = feedback.userNote?.replacingOccurrences(of: "\"", with: "\"\"") ?? ""
            csv += "\(feedback.id),\(feedback.relationshipId),\(feedback.action),\(feedback.oldConfidence),\(feedback.newConfidence),\(feedback.extractionMethod),\(feedback.relationshipType),\(timestamp),\"\(note)\"\n"
        }

        return csv
    }

    // MARK: - Anomaly Detection

    /// Detect anomalies in feedback patterns
    public func detectAnomalies(days: Int = 7, sensitivity: Double = 2.0) async throws -> AnomalyReport {
        guard let store = memoryStore else {
            return AnomalyReport(anomalies: [], timestamp: Int(Date().timeIntervalSince1970))
        }

        let calendar = Calendar.current
        let cutoffDate = calendar.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let cutoffTimestamp = Int(cutoffDate.timeIntervalSince1970)

        let allFeedback = try await store.getAllVerificationFeedback()
        let feedbackInPeriod = allFeedback.filter { $0.timestamp >= cutoffTimestamp }

        var anomalies: [Anomaly] = []

        // Detect sudden confidence drops
        if !feedbackInPeriod.isEmpty {
            let confidenceDrops = feedbackInPeriod.filter { $0.newConfidence < $0.oldConfidence - 0.3 }
            if !confidenceDrops.isEmpty {
                anomalies.append(Anomaly(
                    type: .significantConfidenceDrop,
                    severity: .medium,
                    description: "Detected \(confidenceDrops.count) feedback items with >30% confidence drop",
                    affectedItems: confidenceDrops.map { $0.id },
                    timestamp: Int(Date().timeIntervalSince1970)
                ))
            }
        }

        // Detect rejection spikes
        let dailyRejections = groupFeedbackByDay(feedbackInPeriod)
            .mapValues { feedbacks in feedbacks.filter { $0.action == "reject" }.count }
        if let maxRejections = dailyRejections.values.max(), maxRejections > 10 {
            anomalies.append(Anomaly(
                type: .rejectionSpike,
                severity: .medium,
                description: "Detected spike in rejections: \(maxRejections) rejections in a single day",
                affectedItems: [],
                timestamp: Int(Date().timeIntervalSince1970)
            ))
        }

        // Detect unusual extraction method performance
        let methodMetrics = try await calculateTrainingMetrics(days: days).methodMetrics
        for method in methodMetrics {
            if method.approvalRate < 0.3 && method.totalCount > 5 {
                anomalies.append(Anomaly(
                    type: .lowMethodPerformance,
                    severity: .low,
                    description: "\(method.method) has low approval rate: \(String(format: "%.1f%%", method.approvalRate * 100))",
                    affectedItems: [],
                    timestamp: Int(Date().timeIntervalSince1970)
                ))
            }
        }

        return AnomalyReport(anomalies: anomalies, timestamp: Int(Date().timeIntervalSince1970))
    }

    // MARK: - Helper Methods

    private func validateConfidence(_ confidence: Double) -> Bool {
        return confidence >= 0.0 && confidence <= 1.0
    }

    private func groupFeedbackByDay(_ feedback: [VerificationFeedback]) -> [String: [VerificationFeedback]] {
        var grouped: [String: [VerificationFeedback]] = [:]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        for item in feedback {
            let date = Date(timeIntervalSince1970: TimeInterval(item.timestamp))
            let dayKey = formatter.string(from: date)
            if grouped[dayKey] == nil {
                grouped[dayKey] = []
            }
            grouped[dayKey]?.append(item)
        }

        return grouped
    }
}

// MARK: - Data Models

public struct BatchProcessingResult: Sendable {
    public let processedCount: Int
    public let successCount: Int
    public let duration: Int // milliseconds

    public var successRate: Double {
        guard processedCount > 0 else { return 0 }
        return Double(successCount) / Double(processedCount)
    }
}

public struct TrainingMetrics: Sendable {
    public let totalFeedback: Int
    public let approveCount: Int
    public let rejectCount: Int
    public let correctCount: Int
    public let approvalRate: Double
    public let avgOldConfidence: Double
    public let avgNewConfidence: Double
    public let confidenceImprovement: Double
    public let methodMetrics: [MethodMetrics]
    public let period: Int

    public static func empty() -> TrainingMetrics {
        TrainingMetrics(
            totalFeedback: 0,
            approveCount: 0,
            rejectCount: 0,
            correctCount: 0,
            approvalRate: 0,
            avgOldConfidence: 0,
            avgNewConfidence: 0,
            confidenceImprovement: 0,
            methodMetrics: [],
            period: 0
        )
    }
}

public struct MethodMetrics: Sendable {
    public let method: String
    public var totalCount: Int
    public var approvalRate: Double
    public var avgConfidence: Double
}

public struct RollingWindowMetrics: Sendable {
    public let window7Day: TrainingMetrics
    public let window30Day: TrainingMetrics
    public let window90Day: TrainingMetrics
}

public struct Anomaly: Sendable {
    public enum AnomalyType: String, Sendable {
        case significantConfidenceDrop
        case rejectionSpike
        case lowMethodPerformance
        case unusualPattern
    }

    public enum Severity: String, Sendable {
        case low
        case medium
        case high
    }

    public let type: AnomalyType
    public let severity: Severity
    public let description: String
    public let affectedItems: [String]
    public let timestamp: Int
}

public struct AnomalyReport: Sendable {
    public let anomalies: [Anomaly]
    public let timestamp: Int

    public var hasHighSeverityIssues: Bool {
        anomalies.contains { $0.severity == .high }
    }
}

// MARK: - Error Types

public enum MLTrainingError: LocalizedError {
    case invalidInput(String)
    case processingInProgress
    case storageError(String)
    case invalidMetrics(String)

    public var errorDescription: String? {
        switch self {
        case .invalidInput(let msg):
            return "Invalid input: \(msg)"
        case .processingInProgress:
            return "Batch processing already in progress"
        case .storageError(let msg):
            return "Storage error: \(msg)"
        case .invalidMetrics(let msg):
            return "Invalid metrics: \(msg)"
        }
    }
}
