//
//  AnalyticsTests.swift
//  Foundation Model Router
//
//  Comprehensive tests for Analytics Dashboard implementation.
//  Part of Milestone E: Analytics Dashboard.
//

import XCTest
@testable import Memory
@testable import Models

final class AnalyticsTests: XCTestCase {
    var memoryStore: MemoryStore!
    var relationshipStore: RelationshipStore!
    var analyticsCollector: AnalyticsCollector!
    var analyticsEngine: AnalyticsEngine!
    var metricsCalculator: MetricsCalculator!

    override func setUp() async throws {
        try await super.setUp()

        // Initialize stores
        memoryStore = try MemoryStore()
        relationshipStore = RelationshipStore()
        analyticsCollector = AnalyticsCollector.shared
        analyticsEngine = AnalyticsEngine.shared
        metricsCalculator = MetricsCalculator.shared

        // Initialize dependencies
        relationshipStore.initialize(memoryStore: memoryStore)
        analyticsCollector.initialize(memoryStore: memoryStore)
        analyticsEngine.initialize(memoryStore: memoryStore, relationshipStore: relationshipStore)
        metricsCalculator.initialize(memoryStore: memoryStore, relationshipStore: relationshipStore)
    }

    override func tearDown() async throws {
        try await super.tearDown()
        try? await relationshipStore.reset()
    }

    // MARK: - Analytics Collector Tests

    func testCollectVerificationEvent() async throws {
        // Record verification event
        await analyticsCollector.collectVerificationEvent(
            action: "approve",
            relationshipId: "rel-1",
            metadata: ["confidence": .double(0.95)]
        )

        // Flush events
        await analyticsCollector.flushEvents()

        // Verify event was stored
        let events = try await memoryStore.getAnalyticsEvents(
            eventType: "verification",
            relationshipId: "rel-1"
        )

        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].action, "approve")
        XCTAssertEqual(events[0].relationshipId, "rel-1")
    }

    func testCollectUserBehavior() async throws {
        // Record user behavior
        await analyticsCollector.collectUserBehavior(
            action: "view",
            duration: 2.5,
            metadata: ["page": .string("dashboard")]
        )

        // Flush and verify
        await analyticsCollector.flushEvents()

        let events = try await memoryStore.getAnalyticsEvents(eventType: "user_behavior")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].action, "view")
    }

    func testCollectExtractionMethodPerformance() async throws {
        // Record performance event
        await analyticsCollector.collectExtractionMethodPerformance(
            method: "ai_inference",
            success: true,
            confidence: 0.88
        )

        // Flush and verify
        await analyticsCollector.flushEvents()

        let events = try await memoryStore.getAnalyticsEvents(eventType: "performance")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].action, "ai_inference")
    }

    func testCollectRelationshipTypeAccuracy() async throws {
        // Record relationship type accuracy
        await analyticsCollector.collectRelationshipTypeAccuracy(
            type: "manages",
            approved: true,
            confidence: 0.92
        )

        // Flush and verify
        await analyticsCollector.flushEvents()

        let events = try await memoryStore.getAnalyticsEvents(eventType: "performance")
        XCTAssertEqual(events.count, 1)
    }

    func testAutoFlush() async throws {
        // Collect multiple events
        for i in 0..<10 {
            await analyticsCollector.collectVerificationEvent(
                action: i % 2 == 0 ? "approve" : "reject",
                relationshipId: "rel-\(i)"
            )
        }

        // Wait for auto-flush (10 seconds)
        try await Task.sleep(nanoseconds: 11_000_000_000)

        // Events should be flushed
        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")
        XCTAssertEqual(events.count, 10)
    }

    func testBufferFlushOnThreshold() async throws {
        // Collect 50 events to trigger auto-flush
        for i in 0..<50 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }

        // Give a moment for flush to complete
        try await Task.sleep(nanoseconds: 500_000_000)

        // Verify events were flushed
        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")
        XCTAssertGreaterThanOrEqual(events.count, 50)
    }

    // MARK: - Analytics Engine Tests

    func testGetApprovalRate() async throws {
        // Create test events
        for i in 0..<10 {
            let action = i < 7 ? "approve" : "reject"
            await analyticsCollector.collectVerificationEvent(
                action: action,
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Calculate approval rate
        let rate = try await analyticsEngine.getApprovalRate(timeframe: 86400.0)
        XCTAssertEqual(rate, 0.7, accuracy: 0.01)
    }

    func testGetApprovalRateByType() async throws {
        // Create events with type metadata
        for i in 0..<5 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)",
                metadata: ["relationship_type": .string("manages")]
            )
        }

        for i in 5..<7 {
            await analyticsCollector.collectVerificationEvent(
                action: "reject",
                relationshipId: "rel-\(i)",
                metadata: ["relationship_type": .string("manages")]
            )
        }
        await analyticsCollector.flushEvents()

        // Check approval rate by type
        let rate = try await analyticsEngine.getApprovalRateByType(type: "manages")
        XCTAssertEqual(rate, 5.0/7.0, accuracy: 0.01)
    }

    func testGetApprovalRateByMethod() async throws {
        // Create events with method metadata
        for i in 0..<4 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)",
                metadata: ["extraction_method": .string("heuristic")]
            )
        }

        for i in 4..<5 {
            await analyticsCollector.collectVerificationEvent(
                action: "reject",
                relationshipId: "rel-\(i)",
                metadata: ["extraction_method": .string("heuristic")]
            )
        }
        await analyticsCollector.flushEvents()

        let rate = try await analyticsEngine.getApprovalRateByMethod(method: "heuristic")
        XCTAssertEqual(rate, 0.8, accuracy: 0.01)
    }

    func testGetApprovalRateByUser() async throws {
        // Create events with user metadata
        for i in 0..<6 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)",
                metadata: ["user_id": .string("user-1")]
            )
        }

        for i in 6..<8 {
            await analyticsCollector.collectVerificationEvent(
                action: "reject",
                relationshipId: "rel-\(i)",
                metadata: ["user_id": .string("user-1")]
            )
        }
        await analyticsCollector.flushEvents()

        let rate = try await analyticsEngine.getApprovalRateByUser(userId: "user-1")
        XCTAssertEqual(rate, 0.75, accuracy: 0.01)
    }

    func testGetTrendData() async throws {
        // Create events over time
        let now = Date()
        let calendar = Calendar.current

        for dayOffset in 0..<7 {
            let date = calendar.date(byAdding: .day, value: -dayOffset, to: now)!
            let startOfDay = calendar.startOfDay(for: date)

            // Create 5 + dayOffset events per day
            for i in 0..<(5 + dayOffset) {
                let timestamp = Int(startOfDay.timeIntervalSince1970) + i * 3600
                var event = AnalyticsEvent(
                    eventType: "verification",
                    relationshipId: "rel-\(dayOffset)-\(i)"
                )
                event.timestamp = timestamp
                event.action = i % 2 == 0 ? "approve" : "reject"
                try await memoryStore.recordAnalyticsEvent(event)
            }
        }

        // Get trend data
        let trendData = try await analyticsEngine.getTrendData(metric: "event_count", days: 7)

        XCTAssertEqual(trendData.count, 7)
        XCTAssertGreater(trendData.map { $0.value }.max() ?? 0, 0)
    }

    func testGenerateInsights() async throws {
        // Create test data
        for i in 0..<15 {
            let action = i < 12 ? "approve" : "reject"
            await analyticsCollector.collectVerificationEvent(
                action: action,
                relationshipId: "rel-\(i)",
                metadata: ["confidence": .double(0.80 + Double(i) * 0.01)]
            )
        }
        await analyticsCollector.flushEvents()

        // Generate insights
        let insights = try await analyticsEngine.generateInsights()

        XCTAssertGreaterThan(insights.count, 0)
        XCTAssertTrue(insights.contains { $0.title.contains("Approval") })
    }

    func testGetMetricsSnapshot() async throws {
        // Create test relationships
        for i in 0..<10 {
            let entity1 = Entity(id: "e1-\(i)", canonicalName: "Entity 1", category: "person")
            let entity2 = Entity(id: "e2-\(i)", canonicalName: "Entity 2", category: "person")

            _ = try await relationshipStore.addRelationship(
                from: entity1,
                to: entity2,
                type: .manages,
                confidence: 0.8 + Double(i) * 0.01,
                extractionMethod: "ai_inference"
            )
        }

        // Create verification events
        for i in 0..<8 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Get snapshot
        let snapshot = try await analyticsEngine.getMetricsSnapshot()

        XCTAssertGreater(snapshot.approvalRate, 0.0)
        XCTAssertGreaterThan(snapshot.avgConfidence, 0.0)
        XCTAssertGreater(snapshot.pendingCount, 0)
    }

    // MARK: - Metrics Calculator Tests

    func testCalculateConfidenceImprovement() async throws {
        // Create old events (in the past)
        let calendar = Calendar.current
        let oldStart = calendar.date(byAdding: .day, value: -14, to: Date())!
        let oldEnd = calendar.date(byAdding: .day, value: -7, to: Date())!

        for i in 0..<5 {
            var event = AnalyticsEvent(eventType: "verification", relationshipId: "rel-old-\(i)")
            event.timestamp = Int(oldStart.addingTimeInterval(TimeInterval(i) * 3600).timeIntervalSince1970)
            event.metadata = ["confidence": .double(0.70)]
            try await memoryStore.recordAnalyticsEvent(event)
        }

        // Create new events (recent)
        let newStart = calendar.date(byAdding: .day, value: -7, to: Date())!

        for i in 0..<5 {
            var event = AnalyticsEvent(eventType: "verification", relationshipId: "rel-new-\(i)")
            event.timestamp = Int(newStart.addingTimeInterval(TimeInterval(i) * 3600).timeIntervalSince1970)
            event.metadata = ["confidence": .double(0.85)]
            try await memoryStore.recordAnalyticsEvent(event)
        }

        // Calculate improvement
        let improvement = try await metricsCalculator.calculateConfidenceImprovement(days: 7)

        XCTAssertGreater(improvement, 0.0) // Should show improvement
    }

    func testGetUserAccuracyRates() async throws {
        // Create events for multiple users
        for userId in ["user-1", "user-2"] {
            for i in 0..<5 {
                let action = i < 4 ? "approve" : "reject"
                await analyticsCollector.collectVerificationEvent(
                    action: action,
                    relationshipId: "rel-\(userId)-\(i)",
                    metadata: ["user_id": .string(userId)]
                )
            }
        }
        await analyticsCollector.flushEvents()

        // Get accuracy rates
        let rates = try await metricsCalculator.getUserAccuracyRates()

        XCTAssertEqual(rates.count, 2)
        XCTAssertEqual(rates["user-1"], 0.8, accuracy: 0.01)
        XCTAssertEqual(rates["user-2"], 0.8, accuracy: 0.01)
    }

    func testGetSystemPerformanceMetrics() async throws {
        // Collect some events
        for i in 0..<10 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Get performance metrics
        let metrics = try await metricsCalculator.getSystemPerformanceMetrics()

        XCTAssertGreaterThanOrEqual(metrics.dashboardRenderTime, 0)
        XCTAssertGreaterThanOrEqual(metrics.dataProcessingTime, 0)
        XCTAssertGreaterThanOrEqual(metrics.queryLatency, 0)
    }

    func testPredictHighQualityRelationships() async throws {
        // Create relationships with approval events
        for i in 0..<5 {
            // Create entity for relationships
            let entity = Entity(id: "e-\(i)", canonicalName: "Entity \(i)", category: "person")
            let entity2 = Entity(id: "e2-\(i)", canonicalName: "Entity 2-\(i)", category: "person")

            _ = try await relationshipStore.addRelationship(
                from: entity,
                to: entity2,
                type: .manages,
                confidence: 0.85 + Double(i) * 0.02
            )
        }

        // Create approval events for these relationships
        for i in 0..<5 {
            for j in 0...i {
                await analyticsCollector.collectVerificationEvent(
                    action: "approve",
                    relationshipId: "rel-\(i)",
                    metadata: ["confidence": .double(0.85 + Double(i) * 0.02)]
                )
            }
        }
        await analyticsCollector.flushEvents()

        // Predict high quality
        let predicted = try await metricsCalculator.predictHighQualityRelationships(limit: 3)

        XCTAssertLessThanOrEqual(predicted.count, 3)
    }

    func testGetExtractionMethodEffectiveness() async throws {
        // Record performance for different methods
        let methods = ["ai_inference", "heuristic", "user_defined"]

        for method in methods {
            for i in 0..<5 {
                let success = i < 4 // 80% success rate
                await analyticsCollector.collectExtractionMethodPerformance(
                    method: method,
                    success: success,
                    confidence: 0.85
                )
            }
        }
        await analyticsCollector.flushEvents()

        // Get effectiveness
        let effectiveness = try await metricsCalculator.getExtractionMethodEffectiveness()

        XCTAssertEqual(effectiveness.count, 3)
        for value in effectiveness.values {
            XCTAssertEqual(value, 0.8, accuracy: 0.01)
        }
    }

    // MARK: - Integration Tests

    func testEndToEndAnalyticsFlow() async throws {
        // 1. Create relationships
        for i in 0..<20 {
            let entity1 = Entity(id: "e1-\(i)", canonicalName: "Person \(i)", category: "person")
            let entity2 = Entity(id: "e2-\(i)", canonicalName: "Person \(i+1)", category: "person")

            _ = try await relationshipStore.addRelationship(
                from: entity1,
                to: entity2,
                type: RelationType.allCases[i % RelationType.allCases.count],
                confidence: 0.70 + Double(i % 10) * 0.03,
                extractionMethod: ["ai_inference", "heuristic", "user_defined"][i % 3]
            )
        }

        // 2. Collect verification events
        for i in 0..<15 {
            let action = i < 12 ? "approve" : "reject"
            await analyticsCollector.collectVerificationEvent(
                action: action,
                relationshipId: "rel-\(i)",
                metadata: [
                    "relationship_type": .string(RelationType.allCases[i % RelationType.allCases.count].rawValue),
                    "extraction_method": .string(["ai_inference", "heuristic"][i % 2]),
                    "user_id": .string("test-user")
                ]
            )
        }
        await analyticsCollector.flushEvents()

        // 3. Verify metrics
        let approvalRate = try await analyticsEngine.getApprovalRate()
        XCTAssertEqual(approvalRate, 0.8, accuracy: 0.01)

        let snapshot = try await analyticsEngine.getMetricsSnapshot()
        XCTAssertGreater(snapshot.approvalRate, 0.0)

        let insights = try await analyticsEngine.generateInsights()
        XCTAssertGreater(insights.count, 0)

        let accuracy = try await metricsCalculator.getUserAccuracyRates()
        XCTAssertGreater(accuracy.count, 0)
    }

    func testCachingBehavior() async throws {
        // Create test event
        await analyticsCollector.collectVerificationEvent(
            action: "approve",
            relationshipId: "rel-1"
        )
        await analyticsCollector.flushEvents()

        // Get snapshot twice rapidly
        let snapshot1 = try await analyticsEngine.getMetricsSnapshot()
        let snapshot2 = try await analyticsEngine.getMetricsSnapshot()

        // Should use cache (timestamps should be close)
        XCTAssertEqual(snapshot1.timestamp, snapshot2.timestamp)
    }

    func testEventTimestamps() async throws {
        let before = Int(Date().timeIntervalSince1970)

        await analyticsCollector.collectVerificationEvent(
            action: "approve",
            relationshipId: "rel-1"
        )
        await analyticsCollector.flushEvents()

        let after = Int(Date().timeIntervalSince1970)

        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")
        XCTAssertEqual(events.count, 1)
        XCTAssertGreaterThanOrEqual(events[0].timestamp, before)
        XCTAssertLessThanOrEqual(events[0].timestamp, after)
    }

    func testMetadataHandling() async throws {
        let metadata: [String: AnyCodable] = [
            "confidence": .double(0.95),
            "success": .bool(true),
            "method": .string("ai_inference"),
            "count": .int(42)
        ]

        await analyticsCollector.collectVerificationEvent(
            action: "approve",
            relationshipId: "rel-1",
            metadata: metadata
        )
        await analyticsCollector.flushEvents()

        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")
        XCTAssertEqual(events.count, 1)
        XCTAssertNotNil(events[0].metadata)
    }

    // MARK: - Predictive Metrics Tests

    func testPredictiveMetrics() async throws {
        // Create trend data
        for i in 0..<7 {
            let action = i < 5 ? "approve" : "reject"
            await analyticsCollector.collectVerificationEvent(
                action: action,
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Get predictive metrics
        let predictive = try await analyticsEngine.getPredictiveMetrics(metric: "approval_rate")

        XCTAssertEqual(predictive.metric, "approval_rate")
        XCTAssertGreaterThan(predictive.confidence, 0.0)
        XCTAssertLessThanOrEqual(predictive.confidence, 1.0)
        XCTAssertEqual(predictive.forecastedValues.count, 7)
    }

    func testPredictionAccuracy() async throws {
        // Create consistent trend
        for day in 0..<14 {
            let date = Calendar.current.date(byAdding: .day, value: -day, to: Date())!
            let startOfDay = Calendar.current.startOfDay(for: date)

            for i in 0..<5 {
                let timestamp = Int(startOfDay.timeIntervalSince1970) + i * 3600
                var event = AnalyticsEvent(eventType: "verification", relationshipId: "rel-\(day)-\(i)")
                event.timestamp = timestamp
                event.action = "approve"
                try await memoryStore.recordAnalyticsEvent(event)
            }
        }

        let predictive = try await analyticsEngine.getPredictiveMetrics(metric: "approval_rate")

        // For consistently high approval, forecast should stay high
        XCTAssertGreater(predictive.currentValue, 0.8)
        let forecastAvg = predictive.forecastedValues.map { $0.value }.reduce(0, +) / Double(predictive.forecastedValues.count)
        XCTAssertGreater(forecastAvg, 0.7) // Should forecast high approval continues
    }

    // MARK: - Anomaly Detection Tests

    func testAnomalyDetection() async throws {
        // Create normal baseline
        for i in 0..<10 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Create anomaly (sudden drop)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let startOfYesterday = Calendar.current.startOfDay(for: yesterday)

        for i in 0..<3 {
            let timestamp = Int(startOfYesterday.timeIntervalSince1970) + i * 3600
            var event = AnalyticsEvent(eventType: "verification", relationshipId: "anom-\(i)")
            event.timestamp = timestamp
            event.action = "reject"
            try await memoryStore.recordAnalyticsEvent(event)
        }

        let anomalies = try await analyticsEngine.detectAnomalies(metric: "approval_rate")

        XCTAssertGreaterThan(anomalies.count, 0)
        for anomaly in anomalies {
            XCTAssertNotNil(anomaly.severity)
            XCTAssertNotNil(anomaly.description)
        }
    }

    // MARK: - User Segmentation Tests

    func testUserSegmentation() async throws {
        // Create events for different user segments
        for userId in ["premium_user_1", "premium_user_2"] {
            for i in 0..<8 {
                await analyticsCollector.collectVerificationEvent(
                    action: "approve",
                    relationshipId: "rel-\(userId)-\(i)",
                    metadata: ["user_type": .string("premium")]
                )
            }
        }

        for userId in ["free_user_1", "free_user_2"] {
            for i in 0..<5 {
                await analyticsCollector.collectVerificationEvent(
                    action: i < 3 ? "approve" : "reject",
                    relationshipId: "rel-\(userId)-\(i)",
                    metadata: ["user_type": .string("free")]
                )
            }
        }
        await analyticsCollector.flushEvents()

        // Get segmented metrics
        let premiumRate = try await analyticsEngine.getApprovalRateForSegment(
            criteria: ["user_type": "premium"]
        )
        let freeRate = try await analyticsEngine.getApprovalRateForSegment(
            criteria: ["user_type": "free"]
        )

        XCTAssertEqual(premiumRate, 1.0) // 100% approval for premium
        XCTAssertEqual(freeRate, 0.6, accuracy: 0.01) // 60% approval for free
        XCTAssertGreater(premiumRate, freeRate) // Premium should be better
    }

    // MARK: - Period Comparison Tests

    func testPeriodComparison() async throws {
        let calendar = Calendar.current

        // Period 1: 14-7 days ago (lower approval)
        let period1Start = calendar.date(byAdding: .day, value: -14, to: Date())!
        let period1End = calendar.date(byAdding: .day, value: -7, to: Date())!

        for i in 0..<10 {
            let date = calendar.date(byAdding: .hour, value: i, to: period1Start)!
            var event = AnalyticsEvent(eventType: "verification", relationshipId: "p1-rel-\(i)")
            event.timestamp = Int(date.timeIntervalSince1970)
            event.action = i < 5 ? "approve" : "reject" // 50% approval
            try await memoryStore.recordAnalyticsEvent(event)
        }

        // Period 2: 7-0 days ago (higher approval)
        let period2Start = calendar.date(byAdding: .day, value: -7, to: Date())!
        let period2End = Date()

        for i in 0..<10 {
            let date = calendar.date(byAdding: .hour, value: i, to: period2Start)!
            var event = AnalyticsEvent(eventType: "verification", relationshipId: "p2-rel-\(i)")
            event.timestamp = Int(date.timeIntervalSince1970)
            event.action = i < 8 ? "approve" : "reject" // 80% approval
            try await memoryStore.recordAnalyticsEvent(event)
        }

        let comparison = try await analyticsEngine.comparePeriods(metric: "approval_rate", period1Days: 7, period2Days: 7)

        XCTAssertGreater(comparison.period2Value, comparison.period1Value) // Period 2 should be better
        XCTAssertGreater(comparison.changePercent, 0) // Positive change
        XCTAssertEqual(comparison.trend, "up")
    }

    // MARK: - Goal Tracking Tests

    func testGoalTracking() async throws {
        let deadline = Int(Date(timeIntervalSinceNow: 604800).timeIntervalSince1970) // 1 week from now

        var goal = AnalyticsGoal(
            name: "Improve Approval Rate",
            metric: "approval_rate",
            targetValue: 0.85,
            currentValue: 0.70,
            deadline: deadline
        )

        // Update goal status
        goal = try await metricsCalculator.checkGoalStatus(goal: goal, currentValue: 0.72)
        XCTAssertEqual(goal.status, "on_track")

        // Simulate achieving goal
        goal = try await metricsCalculator.checkGoalStatus(goal: goal, currentValue: 0.85)
        XCTAssertEqual(goal.status, "completed")
    }

    // MARK: - Alert Checking Tests

    func testAlertThresholds() async throws {
        let alert = AnalyticsAlert(
            name: "Low Approval Rate",
            metric: "approval_rate",
            condition: "less_than",
            threshold: 0.60
        )

        // Should trigger when below threshold
        let triggered = try await metricsCalculator.checkAlertThreshold(alert: alert, currentValue: 0.50)
        XCTAssertTrue(triggered)

        // Should not trigger when above threshold
        let notTriggered = try await metricsCalculator.checkAlertThreshold(alert: alert, currentValue: 0.70)
        XCTAssertFalse(notTriggered)
    }

    // MARK: - A/B Test Analysis Tests

    func testABTestAnalysis() async throws {
        let controlMetrics = [0.70, 0.72, 0.68, 0.71, 0.69]
        let treatmentMetrics = [0.78, 0.80, 0.76, 0.82, 0.79]

        let result = try await metricsCalculator.analyzeABTest(
            controlMetrics: controlMetrics,
            treatmentMetrics: treatmentMetrics
        )

        XCTAssertGreater(result.improvement, 0) // Treatment should be better
        XCTAssertGreater(result.treatmentMetric, result.controlMetric)
        XCTAssertLessThan(result.pValue, 0.1) // Should be significant
    }

    // MARK: - Data Export Tests

    func testExportEventsAsJSON() async throws {
        // Create test events
        for i in 0..<5 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        let export = try await metricsCalculator.exportEventsAsJSON(limit: 10)

        XCTAssertEqual(export.format, "json")
        XCTAssertEqual(export.rowCount, 5)
        XCTAssertTrue(export.data.contains("approval"))
    }

    func testExportEventsAsCSV() async throws {
        // Create test events
        for i in 0..<5 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        let export = try await metricsCalculator.exportEventsAsCSV(limit: 10)

        XCTAssertEqual(export.format, "csv")
        XCTAssertEqual(export.rowCount, 5)
        XCTAssertTrue(export.data.contains("eventType"))
        XCTAssertTrue(export.data.contains("verification"))
    }

    // MARK: - Data Integrity Tests

    func testDataIntegrityWithLargeVolume() async throws {
        // Insert large number of events
        for i in 0..<100 {
            await analyticsCollector.collectVerificationEvent(
                action: i % 3 == 0 ? "reject" : "approve",
                relationshipId: "rel-\(i % 10)",
                metadata: ["batch": .int(i / 25)]
            )
        }
        await analyticsCollector.flushEvents()

        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")
        XCTAssertGreaterThanOrEqual(events.count, 100) // All events recorded

        // Verify calculation accuracy
        let approvalRate = try await analyticsEngine.getApprovalRate()
        let expectedRate = Double(events.filter { $0.action == "approve" }.count) / Double(events.count)
        XCTAssertEqual(approvalRate, expectedRate, accuracy: 0.01)
    }

    func testDashboardRenderTime() async throws {
        // Create sufficient test data
        for i in 0..<20 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }
        await analyticsCollector.flushEvents()

        // Get metrics and measure calculation time
        let start = Date()
        _ = try await analyticsEngine.getMetricsSnapshot()
        let calculationTime = Int(Date().timeIntervalSince(start) * 1000)

        // Should be well under 250ms
        XCTAssertLessThan(calculationTime, 250)
    }

    // MARK: - Edge Case Tests

    func testEmptyDatasetHandling() async throws {
        // Should not crash with no data
        let snapshot = try await analyticsEngine.getMetricsSnapshot()
        XCTAssertEqual(snapshot.approvalRate, 0.0)

        let insights = try await analyticsEngine.generateInsights()
        XCTAssertGreaterThan(insights.count, 0) // Should still generate insights

        let trend = try await analyticsEngine.getTrendData(metric: "approval_rate")
        XCTAssertGreaterThan(trend.count, 0) // Should return data for days
    }

    func testEventTimestampOrdering() async throws {
        // Create events with specific timestamps
        let now = Date()
        let oneHourAgo = now.addingTimeInterval(-3600)
        let twoHoursAgo = now.addingTimeInterval(-7200)

        var event1 = AnalyticsEvent(eventType: "verification", relationshipId: "rel-1")
        event1.timestamp = Int(twoHoursAgo.timeIntervalSince1970)
        event1.action = "approve"

        var event2 = AnalyticsEvent(eventType: "verification", relationshipId: "rel-2")
        event2.timestamp = Int(oneHourAgo.timeIntervalSince1970)
        event2.action = "approve"

        var event3 = AnalyticsEvent(eventType: "verification", relationshipId: "rel-3")
        event3.timestamp = Int(now.timeIntervalSince1970)
        event3.action = "reject"

        try await memoryStore.recordAnalyticsEvent(event1)
        try await memoryStore.recordAnalyticsEvent(event2)
        try await memoryStore.recordAnalyticsEvent(event3)

        let events = try await memoryStore.getAnalyticsEvents(eventType: "verification")

        // Should be ordered by timestamp descending
        XCTAssertEqual(events[0].timestamp, Int(now.timeIntervalSince1970))
        XCTAssertEqual(events[2].timestamp, Int(twoHoursAgo.timeIntervalSince1970))
    }

    func testOptimizedEventBatching() async throws {
        // Test that batching works efficiently
        let startBuffer = await analyticsCollector.getBufferSize()

        for i in 0..<20 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }

        let afterCollection = await analyticsCollector.getBufferSize()
        XCTAssertEqual(afterCollection, 20)

        // Should auto-flush at 25 threshold
        for i in 20..<26 {
            await analyticsCollector.collectVerificationEvent(
                action: "approve",
                relationshipId: "rel-\(i)"
            )
        }

        try await Task.sleep(nanoseconds: 100_000_000) // Give flush time

        let afterFlush = await analyticsCollector.getBufferSize()
        XCTAssertLessThan(afterFlush, 26) // Should have flushed
    }
}
