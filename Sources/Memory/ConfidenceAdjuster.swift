//
//  ConfidenceAdjuster.swift
//  Foundation Model Router
//
//  Confidence prediction and adjustment using historical feedback patterns.
//  Implements ML-driven confidence scoring optimization.
//  Part of Milestone C: ML Training Integration.
//

import Foundation

/// Predicts and adjusts confidence scores based on historical feedback patterns
@globalActor
public actor ConfidenceAdjuster {
    public static let shared = ConfidenceAdjuster()

    private weak var memoryStore: MemoryStore?
    private weak var mlTrainingPipeline: MLTrainingPipeline?

    // Cache for prediction models
    private var methodModels: [String: MethodPredictionModel] = [:]
    private var lastModelUpdate: Date = Date.distantPast

    private init() {}

    // MARK: - Initialization

    public func initialize(
        memoryStore: MemoryStore,
        mlTrainingPipeline: MLTrainingPipeline
    ) {
        self.memoryStore = memoryStore
        self.mlTrainingPipeline = mlTrainingPipeline
    }

    // MARK: - Confidence Prediction

    /// Predict the accuracy of a confidence score based on extraction method
    public func predictAccuracy(
        confidence: Double,
        extractionMethod: String,
        relationshipType: String
    ) async throws -> AccuracyPrediction {
        let startTime = Date()

        // Ensure models are up-to-date
        await updateModelsIfNeeded()

        guard let model = methodModels[extractionMethod] else {
            // No data yet, return neutral prediction
            return AccuracyPrediction(
                predictedAccuracy: confidence,
                confidence: 0.5,
                adjustedConfidence: confidence,
                reasoning: "No historical data available for \(extractionMethod)",
                predictedAccuracyBand: accuracyBand(confidence),
                duration: Int(Date().timeIntervalSince(startTime) * 1000)
            )
        }

        // Calculate bias correction for this method
        let biasCorrection = confidence - model.avgHistoricalConfidence
        let adjustedScore = max(0.0, min(1.0, confidence + biasCorrection * 0.3))

        // Calculate prediction confidence
        let samplesCount = Double(model.totalSamples)
        let predictionConfidence = min(0.95, samplesCount / 100.0)

        return AccuracyPrediction(
            predictedAccuracy: adjustedScore,
            confidence: predictionConfidence,
            adjustedConfidence: adjustedScore,
            reasoning: "Based on \(model.totalSamples) historical samples; approval rate: \(String(format: "%.1f%%", model.approvalRate * 100))",
            predictedAccuracyBand: accuracyBand(adjustedScore),
            duration: Int(Date().timeIntervalSince(startTime) * 1000)
        )
    }

    /// Adjust confidence based on similar historical relationships
    public func adjustConfidenceFromHistory(
        currentConfidence: Double,
        extractionMethod: String,
        relationshipType: String
    ) async throws -> ConfidenceAdjustment {
        guard let store = memoryStore else {
            return ConfidenceAdjustment(
                originalConfidence: currentConfidence,
                adjustedConfidence: currentConfidence,
                adjustment: 0,
                reason: "Storage unavailable",
                historicalSimilarCount: 0
            )
        }

        let allFeedback = try await store.getAllVerificationFeedback()

        // Find similar items
        let similar = allFeedback.filter { feedback in
            feedback.extractionMethod == extractionMethod &&
            feedback.relationshipType == relationshipType
        }

        guard !similar.isEmpty else {
            return ConfidenceAdjustment(
                originalConfidence: currentConfidence,
                adjustedConfidence: currentConfidence,
                adjustment: 0,
                reason: "No similar historical relationships found",
                historicalSimilarCount: 0
            )
        }

        // Calculate average adjustment from similar items
        let adjustments = similar.map { $0.newConfidence - $0.oldConfidence }
        let avgAdjustment = adjustments.reduce(0, +) / Double(adjustments.count)

        // Apply adjustment with damping to avoid overcorrection
        let damping = 0.5 // Conservative adjustment
        let finalAdjustment = avgAdjustment * damping
        let adjustedConfidence = max(0.0, min(1.0, currentConfidence + finalAdjustment))

        return ConfidenceAdjustment(
            originalConfidence: currentConfidence,
            adjustedConfidence: adjustedConfidence,
            adjustment: adjustedConfidence - currentConfidence,
            reason: "Adjusted based on \(similar.count) similar relationships",
            historicalSimilarCount: similar.count
        )
    }

    /// Predict future accuracy for a set of relationships
    public func predictBatchAccuracy(
        items: [ConfidencePredictionItem]
    ) async throws -> [AccuracyPrediction] {
        var predictions: [AccuracyPrediction] = []

        for item in items {
            let prediction = try await predictAccuracy(
                confidence: item.confidence,
                extractionMethod: item.extractionMethod,
                relationshipType: item.relationshipType
            )
            predictions.append(prediction)
        }

        return predictions
    }

    // MARK: - Model Training

    /// Update prediction models from latest feedback data
    public func updateModels() async throws {
        guard let store = memoryStore else { return }

        let allFeedback = try await store.getAllVerificationFeedback()
        var modelsByMethod: [String: MethodPredictionModel] = [:]

        for feedback in allFeedback {
            let method = feedback.extractionMethod
            var model = modelsByMethod[method] ?? MethodPredictionModel(
                method: method,
                approvalRate: 0,
                rejectionRate: 0,
                avgHistoricalConfidence: 0,
                totalSamples: 0,
                lastUpdated: Date()
            )

            let isApproved = feedback.action == "approve"
            model.totalSamples += 1
            model.approvalRate = Double(allFeedback.filter { $0.action == "approve" && $0.extractionMethod == method }.count) / Double(model.totalSamples)
            model.rejectionRate = Double(allFeedback.filter { $0.action == "reject" && $0.extractionMethod == method }.count) / Double(model.totalSamples)

            modelsByMethod[method] = model
        }

        // Calculate average historical confidence per method
        for (method, var model) in modelsByMethod {
            let methodFeedback = allFeedback.filter { $0.extractionMethod == method }
            if !methodFeedback.isEmpty {
                model.avgHistoricalConfidence = methodFeedback.map { $0.newConfidence }.reduce(0, +) / Double(methodFeedback.count)
            }
            model.lastUpdated = Date()
            methodModels[method] = model
        }
    }

    // MARK: - Recommendation Generation

    /// Generate confidence recommendations for high-uncertainty items
    public func generateRecommendations(
        items: [ConfidenceRecommendationItem],
        threshold: Double = 0.65
    ) async throws -> [ConfidenceRecommendation] {
        var recommendations: [ConfidenceRecommendation] = []

        for item in items {
            if item.confidence < threshold {
                let prediction = try await predictAccuracy(
                    confidence: item.confidence,
                    extractionMethod: item.extractionMethod,
                    relationshipType: item.relationshipType
                )

                if prediction.predictedAccuracy < 0.5 {
                    recommendations.append(ConfidenceRecommendation(
                        relationshipId: item.relationshipId,
                        currentConfidence: item.confidence,
                        recommendedAction: .review,
                        reason: "Low predicted accuracy",
                        suggestedAdjustment: 0,
                        priority: .high
                    ))
                } else {
                    let adjustment = prediction.adjustedConfidence - item.confidence
                    recommendations.append(ConfidenceRecommendation(
                        relationshipId: item.relationshipId,
                        currentConfidence: item.confidence,
                        recommendedAction: adjustment > 0.05 ? .increase : .review,
                        reason: "Historical data suggests adjustment",
                        suggestedAdjustment: adjustment,
                        priority: .medium
                    ))
                }
            }
        }

        return recommendations.sorted { $0.priority.rawValue > $1.priority.rawValue }
    }

    // MARK: - Helper Methods

    private func updateModelsIfNeeded() async {
        let timeSinceUpdate = Date().timeIntervalSince(lastModelUpdate)
        if timeSinceUpdate > 300 { // Update every 5 minutes
            try? await updateModels()
            lastModelUpdate = Date()
        }
    }

    private func accuracyBand(_ score: Double) -> String {
        if score >= 0.85 { return "Very High" }
        if score >= 0.70 { return "High" }
        if score >= 0.55 { return "Medium" }
        if score >= 0.40 { return "Low" }
        return "Very Low"
    }
}

// MARK: - Data Models

public struct AccuracyPrediction: Sendable {
    public let predictedAccuracy: Double
    public let confidence: Double
    public let adjustedConfidence: Double
    public let reasoning: String
    public let predictedAccuracyBand: String
    public let duration: Int // milliseconds
}

public struct ConfidenceAdjustment: Sendable {
    public let originalConfidence: Double
    public let adjustedConfidence: Double
    public let adjustment: Double
    public let reason: String
    public let historicalSimilarCount: Int
}

public struct ConfidencePredictionItem: Sendable {
    public let confidence: Double
    public let extractionMethod: String
    public let relationshipType: String

    public init(
        confidence: Double,
        extractionMethod: String,
        relationshipType: String
    ) {
        self.confidence = confidence
        self.extractionMethod = extractionMethod
        self.relationshipType = relationshipType
    }
}

public struct ConfidenceRecommendationItem: Sendable {
    public let relationshipId: String
    public let confidence: Double
    public let extractionMethod: String
    public let relationshipType: String

    public init(
        relationshipId: String,
        confidence: Double,
        extractionMethod: String,
        relationshipType: String
    ) {
        self.relationshipId = relationshipId
        self.confidence = confidence
        self.extractionMethod = extractionMethod
        self.relationshipType = relationshipType
    }
}

public struct ConfidenceRecommendation: Sendable {
    public enum RecommendedAction: String, Sendable {
        case review
        case increase
        case decrease
        case keep
    }

    public enum Priority: Int, Sendable {
        case low = 1
        case medium = 2
        case high = 3
    }

    public let relationshipId: String
    public let currentConfidence: Double
    public let recommendedAction: RecommendedAction
    public let reason: String
    public let suggestedAdjustment: Double
    public let priority: Priority
}

public struct MethodPredictionModel: Sendable {
    public let method: String
    public var approvalRate: Double
    public var rejectionRate: Double
    public var avgHistoricalConfidence: Double
    public var totalSamples: Int
    public var lastUpdated: Date
}
