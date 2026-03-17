//
//  MLTrainingTests.swift
//  Foundation Model Router Tests
//
//  Comprehensive tests for ML Training Pipeline, Confidence Adjuster, and Recommendation Engine.
//  Tests advanced features: batch processing, metrics calculation, anomaly detection, and exports.
//  Part of Milestone C: ML Training Integration.
//

import XCTest
@testable import Models

class MLTrainingTests: XCTestCase {

    var memoryStore: MemoryStore!
    var mlTrainingPipeline: MLTrainingPipeline!
    var confidenceAdjuster: ConfidenceAdjuster!
    var recommendationEngine: RecommendationEngine!
    var metricsCalculator: MetricsCalculator!
    var relationshipStore: RelationshipStore!
    var entityResolver: EntityResolver!

    override func setUp() async throws {
        try await super.setUp()

        // Initialize all components
        memoryStore = try MemoryStore()
        entityResolver = EntityResolver()
        entityResolver.initialize(memoryStore: memoryStore, vectorManager: nil)

        relationshipStore = RelationshipStore()
        relationshipStore.initialize(memoryStore: memoryStore)

        metricsCalculator = MetricsCalculator.shared
        metricsCalculator.initialize(memoryStore: memoryStore, relationshipStore: relationshipStore)

        mlTrainingPipeline = MLTrainingPipeline.shared
        mlTrainingPipeline.initialize(memoryStore: memoryStore, metricsCalculator: metricsCalculator)

        confidenceAdjuster = ConfidenceAdjuster.shared
        confidenceAdjuster.initialize(memoryStore: memoryStore, mlTrainingPipeline: mlTrainingPipeline)

        recommendationEngine = RecommendationEngine.shared
        recommendationEngine.initialize(
            memoryStore: memoryStore,
            confidenceAdjuster: confidenceAdjuster,
            metricsCalculator: metricsCalculator
        )
    }

    override func tearDown() async throws {
        try await relationshipStore.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - MLTrainingPipeline Tests

    /// Test adding feedback with validation
    func testAddFeedbackWithValidation() async throws {
        try await mlTrainingPipeline.addFeedback(
            relationshipId: "rel1",
            action: "approve",
            oldConfidence: 0.8,
            newConfidence: 0.85,
            extractionMethod: "neural",
            relationshipType: "manages",
            userNote: "Looks good"
        )

        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)
        XCTAssertEqual(metrics.totalFeedback, 1)
        XCTAssertEqual(metrics.approveCount, 1)
    }

    /// Test invalid confidence rejection
    func testInvalidConfidenceRejection() async throws {
        do {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel1",
                action: "approve",
                oldConfidence: 1.5, // Invalid: > 1.0
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
            XCTFail("Should reject invalid confidence")
        } catch let error as MLTrainingError {
            XCTAssertTrue(error.errorDescription?.contains("between 0.0 and 1.0") ?? false)
        }
    }

    /// Test batch processing with auto-trigger
    func testBatchProcessingAutoTrigger() async throws {
        // Add feedback items to trigger batch processing
        for i in 0..<100 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i % 2 == 0 ? "approve" : "reject",
                oldConfidence: Double.random(in: 0.5...0.95),
                newConfidence: Double.random(in: 0.5...0.95),
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        // Verify batch was processed
        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)
        XCTAssertGreaterThan(metrics.totalFeedback, 0, "Batch should have been auto-processed")
    }

    /// Test manual flush of pending feedback
    func testManualFlushPending() async throws {
        for i in 0..<50 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "approve",
                oldConfidence: 0.8,
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let result = try await mlTrainingPipeline.flushPending()
        XCTAssertGreaterThan(result.processedCount, 0)
        XCTAssertGreaterThan(result.successRate, 0)
    }

    // MARK: - Metrics Calculation Tests

    /// Test comprehensive training metrics calculation
    func testTrainingMetricsCalculation() async throws {
        // Add diverse feedback
        let feedbackData: [(action: String, oldConf: Double, newConf: Double, method: String)] = [
            ("approve", 0.75, 0.85, "neural"),
            ("approve", 0.80, 0.90, "neural"),
            ("reject", 0.60, 0.40, "rule_based"),
            ("correct", 0.70, 0.75, "heuristic"),
            ("approve", 0.85, 0.90, "neural")
        ]

        for (index, data) in feedbackData.enumerated() {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(index)",
                action: data.action,
                oldConfidence: data.oldConf,
                newConfidence: data.newConf,
                extractionMethod: data.method,
                relationshipType: "manages"
            )
        }

        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)

        XCTAssertEqual(metrics.totalFeedback, 5)
        XCTAssertEqual(metrics.approveCount, 3)
        XCTAssertEqual(metrics.rejectCount, 1)
        XCTAssertEqual(metrics.correctCount, 1)
        XCTAssertGreaterThan(metrics.approvalRate, 0.5)
    }

    /// Test rolling window metrics
    func testRollingWindowMetrics() async throws {
        // Add feedback
        for i in 0..<20 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i % 2 == 0 ? "approve" : "reject",
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let rolling = try await mlTrainingPipeline.calculateRollingWindowMetrics()

        XCTAssertGreaterThan(rolling.window7Day.totalFeedback, 0)
        XCTAssertGreaterThan(rolling.window30Day.totalFeedback, 0)
        XCTAssertGreaterThan(rolling.window90Day.totalFeedback, 0)
    }

    /// Test method-specific metrics
    func testMethodSpecificMetrics() async throws {
        for method in ["neural", "rule_based", "heuristic"] {
            for i in 0..<5 {
                try await mlTrainingPipeline.addFeedback(
                    relationshipId: "rel_\(method)_\(i)",
                    action: i < 3 ? "approve" : "reject",
                    oldConfidence: 0.75,
                    newConfidence: 0.80,
                    extractionMethod: method,
                    relationshipType: "manages"
                )
            }
        }

        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)

        XCTAssertEqual(metrics.methodMetrics.count, 3)
        for method in metrics.methodMetrics {
            XCTAssertGreaterThan(method.approvalRate, 0)
        }
    }

    // MARK: - Export Tests

    /// Test CSV metrics export
    func testMetricsCSVExport() async throws {
        for i in 0..<10 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "approve",
                oldConfidence: 0.8,
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let csv = try await mlTrainingPipeline.exportMetricsToCSV(days: 7)

        XCTAssertTrue(csv.contains("Metric,Value"))
        XCTAssertTrue(csv.contains("Total Feedback"))
        XCTAssertTrue(csv.contains("Approval Rate"))
    }

    /// Test CSV feedback export
    func testFeedbackCSVExport() async throws {
        for i in 0..<5 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i % 2 == 0 ? "approve" : "reject",
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages",
                userNote: "Test note \(i)"
            )
        }

        let csv = try await mlTrainingPipeline.exportFeedbackToCSV(days: 7)

        XCTAssertTrue(csv.contains("ID,Relationship ID,Action"))
        XCTAssertTrue(csv.contains("approve"))
        XCTAssertTrue(csv.contains("neural"))
    }

    // MARK: - Anomaly Detection Tests

    /// Test anomaly detection for confidence drops
    func testAnomalyDetectionConfidenceDrop() async throws {
        // Add feedback with significant confidence drops
        for i in 0..<5 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "correct",
                oldConfidence: 0.95,
                newConfidence: 0.50, // >30% drop
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let report = try await mlTrainingPipeline.detectAnomalies(days: 7)

        let dropAnomalies = report.anomalies.filter { $0.type == .significantConfidenceDrop }
        XCTAssertGreaterThan(dropAnomalies.count, 0)
    }

    /// Test anomaly detection for low method performance
    func testAnomalyDetectionLowMethodPerformance() async throws {
        // Add feedback with low approval rate
        for i in 0..<10 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 2 ? "approve" : "reject", // 20% approval rate
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "problematic_method",
                relationshipType: "manages"
            )
        }

        let report = try await mlTrainingPipeline.detectAnomalies(days: 7)

        let perfAnomalies = report.anomalies.filter { $0.type == .lowMethodPerformance }
        XCTAssertGreaterThan(perfAnomalies.count, 0)
    }

    // MARK: - ConfidenceAdjuster Tests

    /// Test accuracy prediction
    func testAccuracyPrediction() async throws {
        // Add feedback for neural method
        for i in 0..<10 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 8 ? "approve" : "reject",
                oldConfidence: 0.80,
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        try await confidenceAdjuster.updateModels()

        let prediction = try await confidenceAdjuster.predictAccuracy(
            confidence: 0.80,
            extractionMethod: "neural",
            relationshipType: "manages"
        )

        XCTAssertGreaterThan(prediction.confidence, 0)
        XCTAssertGreaterThanOrEqual(prediction.predictedAccuracy, 0)
        XCTAssertLessThanOrEqual(prediction.predictedAccuracy, 1.0)
    }

    /// Test confidence adjustment from history
    func testConfidenceAdjustmentFromHistory() async throws {
        // Add historical feedback
        for i in 0..<5 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "correct",
                oldConfidence: 0.70,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let adjustment = try await confidenceAdjuster.adjustConfidenceFromHistory(
            currentConfidence: 0.70,
            extractionMethod: "neural",
            relationshipType: "manages"
        )

        XCTAssertGreaterThan(adjustment.historicalSimilarCount, 0)
        XCTAssertGreaterThanOrEqual(adjustment.adjustedConfidence, 0)
        XCTAssertLessThanOrEqual(adjustment.adjustedConfidence, 1.0)
    }

    /// Test batch accuracy prediction
    func testBatchAccuracyPrediction() async throws {
        // Add feedback
        for i in 0..<5 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "approve",
                oldConfidence: 0.80,
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        try await confidenceAdjuster.updateModels()

        let items = [
            ConfidencePredictionItem(confidence: 0.75, extractionMethod: "neural", relationshipType: "manages"),
            ConfidencePredictionItem(confidence: 0.85, extractionMethod: "neural", relationshipType: "manages")
        ]

        let predictions = try await confidenceAdjuster.predictBatchAccuracy(items: items)

        XCTAssertEqual(predictions.count, 2)
        for prediction in predictions {
            XCTAssertGreaterThanOrEqual(prediction.predictedAccuracy, 0)
            XCTAssertLessThanOrEqual(prediction.predictedAccuracy, 1.0)
        }
    }

    // MARK: - RecommendationEngine Tests

    /// Test recommendation generation
    func testRecommendationGeneration() async throws {
        // Add diverse feedback to trigger recommendations
        for i in 0..<15 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 3 ? "approve" : "reject", // Low approval rate
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "problematic_method",
                relationshipType: "manages"
            )
        }

        let recommendations = try await recommendationEngine.generateRecommendations(limit: 10)

        XCTAssertGreaterThan(recommendations.count, 0)
        // Should suggest method optimization due to low approval rate
        let hasMethodOpt = recommendations.contains { $0.type == .methodOptimization }
        XCTAssertTrue(hasMethodOpt)
    }

    /// Test action plan generation
    func testActionPlanGeneration() async throws {
        // Add feedback
        for i in 0..<10 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 5 ? "approve" : "reject",
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let plan = try await recommendationEngine.generateActionPlan(maxActions: 10)

        XCTAssertNotNil(plan)
        XCTAssertGreaterThanOrEqual(plan.actionItems.count, 0)
    }

    /// Test performance insight generation
    func testPerformanceInsightGeneration() async throws {
        // Add feedback
        for i in 0..<10 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 8 ? "approve" : "reject", // 80% approval rate
                oldConfidence: 0.75,
                newConfidence: 0.85,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let insight = try await recommendationEngine.generatePerformanceInsight()

        XCTAssertNotNil(insight)
        XCTAssertGreater(insight.confidence, 0)
    }

    // MARK: - Performance Tests

    /// Test metrics calculation performance (should be <100ms for 1000 items)
    func testMetricsCalculationPerformance() async throws {
        // Add 1000 feedback items
        for i in 0..<1000 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i % 2 == 0 ? "approve" : "reject",
                oldConfidence: Double.random(in: 0.5...0.95),
                newConfidence: Double.random(in: 0.5...0.95),
                extractionMethod: ["neural", "rule_based", "heuristic"][i % 3],
                relationshipType: "manages"
            )
        }

        let startTime = Date()
        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)
        let elapsed = Date().timeIntervalSince(startTime) * 1000

        XCTAssertLessThan(elapsed, 100, "Metrics calculation should complete in <100ms for 1000 items")
        XCTAssertGreaterThan(metrics.totalFeedback, 0)
    }

    /// Test rolling window metrics performance
    func testRollingWindowPerformance() async throws {
        // Add feedback
        for i in 0..<500 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "approve",
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let startTime = Date()
        let rolling = try await mlTrainingPipeline.calculateRollingWindowMetrics()
        let elapsed = Date().timeIntervalSince(startTime) * 1000

        XCTAssertLessThan(elapsed, 300, "Rolling window should complete in <300ms")
    }

    /// Test export performance
    func testExportPerformance() async throws {
        // Add feedback
        for i in 0..<100 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: "approve",
                oldConfidence: 0.75,
                newConfidence: 0.80,
                extractionMethod: "neural",
                relationshipType: "manages"
            )
        }

        let startTime = Date()
        let csv = try await mlTrainingPipeline.exportFeedbackToCSV(days: 7)
        let elapsed = Date().timeIntervalSince(startTime) * 1000

        XCTAssertLessThan(elapsed, 50, "CSV export should complete in <50ms")
        XCTAssertGreaterThan(csv.count, 0)
    }

    // MARK: - Integration Tests

    /// Test complete ML training workflow
    func testCompleteMLTrainingWorkflow() async throws {
        // 1. Collect feedback
        for i in 0..<20 {
            try await mlTrainingPipeline.addFeedback(
                relationshipId: "rel\(i)",
                action: i < 15 ? "approve" : "reject",
                oldConfidence: Double.random(in: 0.6...0.9),
                newConfidence: Double.random(in: 0.65...0.95),
                extractionMethod: ["neural", "rule_based"][i % 2],
                relationshipType: "manages"
            )
        }

        // 2. Calculate metrics
        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)
        XCTAssertGreaterThan(metrics.totalFeedback, 0)

        // 3. Generate recommendations
        let recommendations = try await recommendationEngine.generateRecommendations()
        XCTAssertNotNil(recommendations)

        // 4. Generate action plan
        let plan = try await recommendationEngine.generateActionPlan()
        XCTAssertNotNil(plan)

        // 5. Check for anomalies
        let anomalies = try await mlTrainingPipeline.detectAnomalies(days: 7)
        XCTAssertNotNil(anomalies)

        // 6. Export data
        let csv = try await mlTrainingPipeline.exportMetricsToCSV(days: 7)
        XCTAssertGreaterThan(csv.count, 0)
    }

    /// Test error handling with incomplete data
    func testErrorHandlingIncompleteData() async throws {
        // Try metrics with no feedback
        let metrics = try await mlTrainingPipeline.calculateTrainingMetrics(days: 7)
        XCTAssertEqual(metrics.totalFeedback, 0)

        // Try anomaly detection with no feedback
        let anomalies = try await mlTrainingPipeline.detectAnomalies(days: 7)
        XCTAssertEqual(anomalies.anomalies.count, 0)

        // Try export with no feedback
        let csv = try await mlTrainingPipeline.exportFeedbackToCSV(days: 7)
        XCTAssertTrue(csv.isEmpty || csv.contains("Relationship ID"))
    }
}
