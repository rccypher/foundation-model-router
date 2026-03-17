# ML Training Pipeline - Advanced Usage Guide

## Table of Contents
1. [Architecture Overview](#architecture-overview)
2. [Algorithm Explanations](#algorithm-explanations)
3. [Advanced Patterns](#advanced-patterns)
4. [Performance Optimization](#performance-optimization)
5. [Troubleshooting Guide](#troubleshooting-guide)
6. [Real-World Examples](#real-world-examples)

## Architecture Overview

### Component Relationships

```
┌─────────────────────────────────────────────────────────┐
│  VerificationManager (User Actions)                     │
│  ├─ Approves relationships                              │
│  ├─ Rejects relationships                               │
│  └─ Records feedback                                    │
└──────────────────────┬──────────────────────────────────┘
                       │ addFeedback()
                       ▼
┌──────────────────────────────────────────────────────────┐
│  MLTrainingPipeline (Core Training)                      │
│  ├─ Feedback Buffer (batch size: 100)                    │
│  ├─ Batch Processor                                      │
│  └─ Metrics Calculator                                   │
└──────┬──────────────────────────┬───────────────────────┘
       │ calculateMetrics()        │ detectAnomalies()
       ▼                           ▼
┌──────────────────┐     ┌───────────────────┐
│ ConfidenceAdjuster│     │ RecommendationEngine
│ ├─ Models        │     │ ├─ Suggestions    │
│ ├─ Predictions   │     │ ├─ Action Plans   │
│ └─ Adjustments   │     │ └─ Insights       │
└──────────────────┘     └───────────────────┘
       │                          │
       └────────────┬─────────────┘
                    ▼
         ┌──────────────────────┐
         │ TrainingDashboardView │
         │ (Real-time Display)   │
         └──────────────────────┘
```

### Data Flow

```
1. User Action (approve/reject)
   ├─ VerificationManager.approveRelationship()
   └─ recordFeedback()
       ├─ Create VerificationFeedback
       └─ addFeedback() to MLTrainingPipeline

2. Feedback Buffering
   ├─ Add to feedbackBuffer
   ├─ Check if buffer.count >= 100
   └─ If yes, auto-trigger processBatch()

3. Batch Processing
   ├─ Lock feedbackBuffer
   ├─ Move buffer to batch
   ├─ Insert into database
   └─ Update lastProcessedTimestamp

4. Metrics Calculation
   ├─ Query mlFeedback table
   ├─ Calculate aggregates
   ├─ Group by extraction method
   └─ Generate TrainingMetrics

5. Analysis & Recommendations
   ├─ ConfidenceAdjuster.updateModels()
   ├─ RecommendationEngine.generateRecommendations()
   └─ Dashboard display
```

## Algorithm Explanations

### 1. Batch Processing Algorithm

**Purpose**: Efficiently process feedback in batches to reduce database writes

**Algorithm**:
```
PROCEDURE processBatch():
    LOCK feedbackBuffer

    batch = COPY(feedbackBuffer)
    CLEAR feedbackBuffer

    UNLOCK feedbackBuffer

    SET startTime = NOW()
    SET successCount = 0

    FOR EACH feedback IN batch:
        TRY:
            INSERT feedback INTO database
            successCount++
        CATCH error:
            LOG error and continue

    RETURN BatchProcessingResult(
        processedCount: batch.size,
        successCount: successCount,
        duration: NOW() - startTime
    )
```

**Complexity**: O(n) where n is batch size
**Space**: O(n) for temporary batch copy
**Optimizations**:
- Lock-free read of buffer count
- Single lock acquisition per batch
- Batch insert possible with database optimization

### 2. Rolling Window Metrics Calculation

**Purpose**: Track metrics over 7, 30, and 90-day windows

**Algorithm**:
```
PROCEDURE calculateRollingWindowMetrics():
    CALL calculateMetrics(7)  -> window7Day
    CALL calculateMetrics(30) -> window30Day
    CALL calculateMetrics(90) -> window90Day

    RETURN RollingWindowMetrics(
        window7Day, window30Day, window90Day
    )

PROCEDURE calculateMetrics(days):
    cutoffTime = NOW() - days * 24 * 3600
    feedbackInPeriod = FILTER(allFeedback,
        timestamp >= cutoffTime)

    approveCount = COUNT(feedback.action == "approve")
    rejectCount = COUNT(feedback.action == "reject")
    correctCount = COUNT(feedback.action == "correct")

    approvalRate = approveCount / totalCount
    avgOldConfidence = AVERAGE(feedback.oldConfidence)
    avgNewConfidence = AVERAGE(feedback.newConfidence)
    improvement = avgNewConfidence - avgOldConfidence

    methodMetrics = {}
    FOR EACH method IN UNIQUE(feedback.extractionMethod):
        methodFeedback = FILTER(feedbackInPeriod,
            extractionMethod == method)

        methodMetrics[method] = {
            totalCount: COUNT(methodFeedback),
            approvalRate: RATIO_APPROVED(methodFeedback),
            avgConfidence: AVERAGE(methodFeedback.confidence)
        }

    RETURN TrainingMetrics(...)
```

**Complexity**: O(n) where n is total feedback items
**Optimization**: Precompute daily aggregates for faster windowing

### 3. Anomaly Detection Algorithm

**Purpose**: Identify unusual patterns in feedback data

**Anomalies Detected**:

#### A. Significant Confidence Drops
```
PROCEDURE detectConfidenceDrops(threshold=0.3):
    drops = FILTER(feedback,
        newConfidence < oldConfidence - threshold)

    IF count(drops) > 0:
        CREATE Anomaly(
            type: significantConfidenceDrop,
            severity: MEDIUM,
            description: "Detected X confidence drops",
            affectedItems: map(drops, id)
        )
```

#### B. Rejection Spikes
```
PROCEDURE detectRejectionSpikes():
    dailyRejections = GROUP_BY(feedback, date)
    rejectionCounts = MAP(dailyRejections, count)
    maxRejections = MAX(rejectionCounts)

    IF maxRejections > 10:
        CREATE Anomaly(
            type: rejectionSpike,
            severity: MEDIUM,
            description: "Spike of X rejections detected"
        )
```

#### C. Low Method Performance
```
PROCEDURE detectLowMethodPerformance():
    FOR EACH method IN methods:
        metrics = calculateMethodMetrics(method)

        IF metrics.approvalRate < 0.3
           AND metrics.totalCount > 5:
            CREATE Anomaly(
                type: lowMethodPerformance,
                severity: LOW,
                description: "Method X low performance"
            )
```

**Complexity**: O(n) for all anomaly detection
**Parameters**: Configurable thresholds and sensitivity

### 4. Confidence Prediction Model

**Purpose**: Predict accuracy of confidence scores

**Model Training**:
```
PROCEDURE updateModels():
    models = {}

    FOR EACH feedback IN allFeedback:
        method = feedback.extractionMethod

        IF method NOT IN models:
            models[method] = MethodPredictionModel(method)

        // Count approvals/rejections
        totalCount++
        IF feedback.action == "approve":
            approvalCount++

        // Track confidence values
        confidenceValues.append(feedback.newConfidence)

    // Calculate final metrics
    FOR EACH method IN models:
        model.approvalRate = approvalCount / totalCount
        model.avgConfidence = AVERAGE(confidenceValues)
        model.lastUpdated = NOW()

    RETURN models
```

**Prediction Algorithm**:
```
PROCEDURE predictAccuracy(confidence, method):
    model = getModel(method)

    // Calculate bias correction
    biasCorrection = confidence - model.avgHistoricalConfidence
    adjustedScore = CLAMP(confidence + biasCorrection * 0.3)

    // Calculate confidence in prediction
    sampleSize = model.totalSamples
    predictionConfidence = MIN(0.95, sampleSize / 100.0)

    RETURN AccuracyPrediction(
        predictedAccuracy: adjustedScore,
        confidence: predictionConfidence,
        reasoning: explanation
    )
```

**Key Insights**:
- Bias correction: 30% of historical bias applied
- Confidence increases with sample size (up to 95%)
- Linear confidence growth: 1 sample = 1% confidence

### 5. Recommendation Generation

**Purpose**: Provide actionable insights for system improvement

**Algorithm**:
```
PROCEDURE generateRecommendations():
    recommendations = []

    // 1. Low-performing methods
    FOR EACH method IN methods:
        metrics = calculateMethodMetrics(method)
        IF metrics.approvalRate < 0.5:
            ADD Recommendation(
                type: methodOptimization,
                priority: HIGH,
                title: "Optimize {method}",
                impact: "5-10% accuracy improvement"
            )

    // 2. Confidence calibration
    avgOverestimate = AVERAGE(
        feedback.oldConfidence - expectedConfidence)
    IF avgOverestimate > 0.1:
        ADD Recommendation(
            type: confidenceCalibration,
            priority: MEDIUM
        )

    // 3. Quality issues
    rejectedHighConfidence = FILTER(feedback,
        action == "reject" AND oldConfidence > 0.75)
    IF count(rejectedHighConfidence) > 0:
        ADD Recommendation(
            type: qualityImprovement,
            priority: HIGH
        )

    SORT recommendations BY priority DESC
    RETURN FIRST(recommendations, limit)
```

**Priority Calculation**:
- HIGH: Directly impacts accuracy/quality
- MEDIUM: Improves efficiency or calibration
- LOW: Nice-to-have optimizations

## Advanced Patterns

### Pattern 1: Continuous Model Updating

```swift
// Update models automatically every 5 minutes
class ModelUpdateTask {
    let adjuster = ConfidenceAdjuster.shared

    func startAutoUpdate() {
        Task {
            while !Task.isCancelled {
                try? await adjuster.updateModels()
                try? await Task.sleep(nanoseconds: 300_000_000_000) // 5 min
            }
        }
    }
}
```

### Pattern 2: Real-Time Anomaly Alerts

```swift
// Monitor for anomalies in real-time
class AnomalyMonitor {
    let pipeline = MLTrainingPipeline.shared
    let alertManager: AlertManager

    func monitorAnomalies() {
        Task {
            while !Task.isCancelled {
                let report = try? await pipeline.detectAnomalies(days: 1, sensitivity: 2.0)
                if let report = report, report.hasHighSeverityIssues {
                    for anomaly in report.anomalies.filter({ $0.severity == .high }) {
                        await alertManager.sendAlert(anomaly)
                    }
                }
                try? await Task.sleep(nanoseconds: 60_000_000_000) // 1 min
            }
        }
    }
}
```

### Pattern 3: Hierarchical Metrics Aggregation

```swift
// Aggregate metrics across different dimensions
struct MetricsAggregator {
    let pipeline = MLTrainingPipeline.shared

    func getHierarchicalMetrics() async throws {
        // Get metrics at different levels
        let overall = try await pipeline.calculateTrainingMetrics(days: 30)

        // Group by extraction method
        let byMethod = Dictionary(grouping: overall.methodMetrics, by: { $0.method })

        // Calculate daily trend
        let daily = (0..<30).map { day in
            (day: day, metrics: try await pipeline.calculateTrainingMetrics(days: 1))
        }

        return (overall, byMethod, daily)
    }
}
```

### Pattern 4: Feedback-Driven Model Selection

```swift
// Choose best performing method dynamically
class AdaptiveMethodSelector {
    let adjuster = ConfidenceAdjuster.shared

    async func selectBestMethod(for type: String) throws -> String {
        try await adjuster.updateModels()

        let predictions = try await adjuster.predictBatchAccuracy(
            items: candidateMethods.map { method in
                ConfidencePredictionItem(
                    confidence: 0.7,
                    extractionMethod: method,
                    relationshipType: type
                )
            }
        )

        return predictions
            .enumerated()
            .max(by: { $0.element.predictedAccuracy < $1.element.predictedAccuracy })
            .map { candidateMethods[$0.offset] } ?? "default"
    }
}
```

## Performance Optimization

### Optimization 1: Batch Size Tuning

```swift
// Adjust batch size based on system load
class AdaptiveBatchProcessor {
    let pipeline = MLTrainingPipeline.shared
    private var batchSize = 100

    func adjustBatchSize(based on metrics: PerformanceMetrics) {
        if metrics.dataProcessingTime > 100 {
            batchSize = max(50, batchSize - 10) // Reduce batch size
        } else if metrics.dataProcessingTime < 50 {
            batchSize = min(500, batchSize + 10) // Increase batch size
        }
    }
}
```

### Optimization 2: Lazy Metric Calculation

```swift
// Calculate expensive metrics on-demand
class LazyMetricsCalculator {
    let pipeline = MLTrainingPipeline.shared
    private var cachedMetrics: TrainingMetrics?
    private var cacheTime: Date = .distantPast

    func getMetrics(forceRefresh: Bool = false) async throws -> TrainingMetrics {
        if !forceRefresh && cacheTime.timeIntervalSinceNow > -300 { // 5 min cache
            return cachedMetrics ?? .empty()
        }

        let metrics = try await pipeline.calculateTrainingMetrics(days: 7)
        cachedMetrics = metrics
        cacheTime = Date()
        return metrics
    }
}
```

### Optimization 3: Parallel Anomaly Detection

```swift
// Detect multiple anomaly types in parallel
func detectAnomaliesParallel(feedback: [VerificationFeedback]) async throws {
    async let drops = detectConfidenceDrops(feedback)
    async let spikes = detectRejectionSpikes(feedback)
    async let lowPerf = detectLowMethodPerformance(feedback)

    let (d, s, l) = await (drops, spikes, lowPerf)
    return AnomalyReport(anomalies: d + s + l)
}
```

## Troubleshooting Guide

### Issue 1: Batch Processing Stuck

**Symptoms**: Feedback not being processed, buffer keeps growing

**Diagnosis**:
```swift
// Check buffer state
let pipeline = MLTrainingPipeline.shared
// Add logging in processBatch()
// Verify database connectivity
```

**Solutions**:
1. Manually call `flushPending()`:
   ```swift
   let result = try await pipeline.flushPending()
   print("Flushed: \(result.processedCount) items")
   ```

2. Check database:
   ```swift
   let store = memoryStore
   let feedback = try await store.getAllVerificationFeedback()
   print("Database has \(feedback.count) items")
   ```

3. Increase batch size temporarily if processing is slow

### Issue 2: Anomalies Not Detected

**Symptoms**: Expected anomalies not showing in reports

**Diagnosis**:
```swift
// Check data
let feedback = try await store.getAllVerificationFeedback()
print("Total feedback: \(feedback.count)")

// Check thresholds
let report = try await pipeline.detectAnomalies(days: 7, sensitivity: 2.0)
print("Anomalies found: \(report.anomalies.count)")
```

**Solutions**:
1. Reduce sensitivity value (lower = more sensitive):
   ```swift
   let report = try await pipeline.detectAnomalies(days: 7, sensitivity: 1.5)
   ```

2. Check time window is correct:
   ```swift
   // Ensure you're looking at the right time period
   let oldData = try await pipeline.detectAnomalies(days: 30)
   let recentData = try await pipeline.detectAnomalies(days: 1)
   ```

### Issue 3: Inaccurate Confidence Predictions

**Symptoms**: Predictions don't match actual results

**Solutions**:
1. Train models with more data:
   ```swift
   let feedback = try await store.getAllVerificationFeedback()
   if feedback.count < 50 {
       // Need more training data
   }
   ```

2. Check method has sufficient samples:
   ```swift
   let metrics = try await pipeline.calculateTrainingMetrics(days: 30)
   for method in metrics.methodMetrics {
       print("\(method.method): \(method.totalCount) samples")
       if method.totalCount < 10 {
           // Too few samples for accurate prediction
       }
   }
   ```

3. Adjust damping factor in ConfidenceAdjuster:
   ```swift
   // Current: 0.5 damping (50% of historical adjustment applied)
   // Increase for more aggressive correction, decrease for conservative
   let damping = 0.3 // More conservative
   ```

### Issue 4: Performance Degradation

**Symptoms**: Metrics calculation taking >100ms

**Solutions**:
1. Check data volume:
   ```swift
   let feedback = try await store.getAllVerificationFeedback()
   print("Processing \(feedback.count) items")
   // If > 10,000, consider archiving old data
   ```

2. Use time windows:
   ```swift
   // Only calculate recent metrics
   let recent = try await pipeline.calculateTrainingMetrics(days: 7)
   // Not 90 days
   ```

3. Monitor performance:
   ```swift
   let startTime = Date()
   let metrics = try await pipeline.calculateTrainingMetrics(days: 7)
   let duration = Date().timeIntervalSince(startTime)
   print("Duration: \(duration * 1000)ms")
   ```

## Real-World Examples

### Example 1: Quality Assurance Workflow

```swift
// Monitor extraction quality in real-time
class QAWorkflow {
    let pipeline = MLTrainingPipeline.shared
    let engine = RecommendationEngine.shared

    async func monitorQuality() {
        // Get hourly metrics
        let metrics = try await pipeline.calculateTrainingMetrics(days: 1)

        // Check approval rate
        if metrics.approvalRate < 0.80 {
            // Quality below threshold
            let anomalies = try await pipeline.detectAnomalies(days: 1, sensitivity: 3.0)
            for anomaly in anomalies.anomalies where anomaly.severity == .high {
                // Escalate to QA team
                notifyQATeam(anomaly)
            }
        }

        // Get recommendations
        let recommendations = try await engine.generateRecommendations()
        for rec in recommendations where rec.priority == .high {
            // Take action
            executeRecommendation(rec)
        }
    }
}
```

### Example 2: Method Performance Tracking

```swift
// Track performance by extraction method
class MethodAnalytics {
    let pipeline = MLTrainingPipeline.shared

    async func compareMethodPerformance() throws {
        let metrics = try await pipeline.calculateTrainingMetrics(days: 30)

        // Rank methods by approval rate
        let ranked = metrics.methodMetrics
            .sorted { $0.approvalRate > $1.approvalRate }

        print("Method Rankings (30-day):")
        for (i, method) in ranked.enumerated() {
            print("""
            \(i+1). \(method.method)
               Approval Rate: \(method.approvalRate * 100)%
               Avg Confidence: \(method.avgConfidence)
               Total Items: \(method.totalCount)
            """)
        }
    }
}
```

### Example 3: Automated Model Retraining

```swift
// Automatically retrain when performance drops
class AutoRetrainingSystem {
    let engine = RecommendationEngine.shared
    let adjuster = ConfidenceAdjuster.shared

    async func checkAndRetrain() throws {
        // Get performance insight
        let insight = try await engine.generatePerformanceInsight()

        // Check trend
        if insight.trend == .declining {
            print("Performance declining, triggering retraining...")

            // Update confidence models
            try await adjuster.updateModels()

            // Get action plan
            let plan = try await engine.generateActionPlan()

            // Execute improvements
            for action in plan.actionItems {
                executeAction(action)
            }
        }
    }
}
```

### Example 4: Custom Export Pipeline

```swift
// Export and archive training data
class DataExporter {
    let pipeline = MLTrainingPipeline.shared

    async func dailyExport() throws {
        // Export metrics summary
        let metricsCSV = try await pipeline.exportMetricsToCSV(days: 1)

        // Export detailed feedback
        let feedbackCSV = try await pipeline.exportFeedbackToCSV(days: 1)

        // Save to files
        let timestamp = DateFormatter.iso8601.string(from: Date())
        saveToFile("metrics_\(timestamp).csv", metricsCSV)
        saveToFile("feedback_\(timestamp).csv", feedbackCSV)

        // Upload to analytics platform
        await uploadToAnalyticsPlatform(metricsCSV, feedbackCSV)

        // Archive if older than 90 days
        archiveOldData(olderThan: 90)
    }
}
```

This advanced guide provides deep insights into the ML Training Pipeline architecture, algorithms, and practical optimization strategies.
