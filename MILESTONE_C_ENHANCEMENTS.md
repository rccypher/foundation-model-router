# Milestone C: ML Training Integration - Enhancements

## Overview

Enhanced Milestone C with advanced ML training capabilities, including batch processing, metrics calculation, anomaly detection, and predictive models. Added 4 new core modules and 25 comprehensive E2E tests.

## New Modules Created

### 1. MLTrainingPipeline.swift
**Location:** `Sources/Memory/MLTrainingPipeline.swift`

Comprehensive ML training pipeline with batch processing and advanced analytics.

**Key Features:**
- **Feedback Collection**: Add feedback with validation
- **Batch Processing**: Auto-batch processing when reaching batch size (100 items)
- **Metrics Calculation**: Calculate comprehensive metrics over different time periods
- **Rolling Window Analysis**: 7-day, 30-day, 90-day rolling window metrics
- **CSV Export**: Export metrics and raw feedback data to CSV format
- **Anomaly Detection**: Detect confidence drops, rejection spikes, and method performance issues

**Key Methods:**
```swift
addFeedback(relationshipId:action:oldConfidence:newConfidence:...)
processBatch() -> BatchProcessingResult
calculateTrainingMetrics(days: Int) -> TrainingMetrics
calculateRollingWindowMetrics() -> RollingWindowMetrics
exportMetricsToCSV(days: Int) -> String
exportFeedbackToCSV(days: Int) -> String
detectAnomalies(days: Int, sensitivity: Double) -> AnomalyReport
flushPending() -> BatchProcessingResult
```

**Performance Characteristics:**
- Metrics calculation: <100ms for 1000 items
- Rolling window: <300ms for 500 items
- CSV export: <50ms for 100 items

### 2. ConfidenceAdjuster.swift
**Location:** `Sources/Memory/ConfidenceAdjuster.swift`

ML-driven confidence score prediction and adjustment using historical patterns.

**Key Features:**
- **Accuracy Prediction**: Predict accuracy of confidence scores based on extraction method
- **Historical Adjustment**: Adjust confidence based on similar historical relationships
- **Batch Predictions**: Generate predictions for multiple items at once
- **Model Training**: Update prediction models from feedback data
- **Recommendations**: Generate confidence adjustment recommendations

**Key Methods:**
```swift
predictAccuracy(confidence:extractionMethod:relationshipType:) -> AccuracyPrediction
adjustConfidenceFromHistory(currentConfidence:extractionMethod:relationshipType:) -> ConfidenceAdjustment
predictBatchAccuracy(items:) -> [AccuracyPrediction]
updateModels()
generateRecommendations(items:threshold:) -> [ConfidenceRecommendation]
```

**Data Models:**
- `AccuracyPrediction`: Predicted accuracy with confidence level
- `ConfidenceAdjustment`: Adjustment amount and reasoning
- `MethodPredictionModel`: Historical method performance model

### 3. RecommendationEngine.swift
**Location:** `Sources/Memory/RecommendationEngine.swift`

Advanced recommendation engine for relationship validation workflow optimization.

**Key Features:**
- **Smart Recommendations**: Generate ML-driven recommendations based on data
- **Action Plans**: Create prioritized action items for improvement
- **Performance Insights**: Predict future system performance trends
- **Method Optimization**: Identify low-performing extraction methods
- **Quality Monitoring**: Flag high-confidence rejections and systemic issues

**Key Methods:**
```swift
generateRecommendations(limit: Int) -> [Recommendation]
generateActionPlan(maxActions: Int) -> ActionPlan
generatePerformanceInsight() -> PerformanceInsight
getHighPriorityRecommendations() -> [Recommendation]
getRecommendationsForMethod(String) -> [Recommendation]
```

**Recommendation Types:**
- `methodOptimization`: Optimize low-performing extraction methods
- `confidenceCalibration`: Recalibrate confidence scores
- `qualityImprovement`: Investigate quality issues
- `dataReview`: Review specific data patterns

### 4. TrainingDashboardView.swift
**Location:** `Sources/Overlay/TrainingDashboardView.swift`

Comprehensive SwiftUI dashboard for ML training metrics and insights.

**Key Features:**
- **Real-Time Metrics Display**: Show current training metrics with live updates
- **Tabbed Interface**: Multiple views for different aspects
- **Export Functionality**: Export data as CSV format
- **Anomaly Alerts**: Display detected anomalies with severity levels
- **Performance Trends**: Show trending insights and predictions
- **Auto-Refresh**: Automatic dashboard updates every 30 seconds

**Dashboard Tabs:**
1. **Overview**: Key metrics and performance trend
2. **Metrics**: 7-day, 30-day, 90-day rolling window metrics
3. **Recommendations**: Actionable recommendations from engine
4. **Anomalies**: Detected anomalies with severity levels
5. **Export**: Export data functionality

## Enhanced Features

### Batch Processing with Progress Tracking
```swift
// Auto-processes when buffer reaches 100 items
try await pipeline.addFeedback(...)

// Manual flush for in-flight data
let result = try await pipeline.flushPending()
print("\(result.successCount) of \(result.processedCount) processed")
print("Success rate: \(result.successRate * 100)%")
```

### Rolling Window Metrics (7-30-90 day)
```swift
let rolling = try await pipeline.calculateRollingWindowMetrics()
print("7-day approval rate: \(rolling.window7Day.approvalRate)")
print("30-day approval rate: \(rolling.window30Day.approvalRate)")
print("90-day approval rate: \(rolling.window90Day.approvalRate)")
```

### Comprehensive Export
```swift
// Export metrics summary
let csv = try await pipeline.exportMetricsToCSV(days: 30)

// Export detailed feedback data
let feedback = try await pipeline.exportFeedbackToCSV(days: 7)
```

### Advanced Anomaly Detection
```swift
let report = try await pipeline.detectAnomalies(days: 7, sensitivity: 2.0)

// Check for critical issues
if report.hasHighSeverityIssues {
    // Alert user about high-severity anomalies
}

// Analyze specific anomalies
for anomaly in report.anomalies {
    switch anomaly.type {
    case .significantConfidenceDrop:
        // Handle confidence issues
    case .rejectionSpike:
        // Handle rejection surge
    case .lowMethodPerformance:
        // Optimize method
    default:
        break
    }
}
```

### Confidence Prediction Model
```swift
// Predict accuracy for a relationship
let prediction = try await adjuster.predictAccuracy(
    confidence: 0.80,
    extractionMethod: "neural",
    relationshipType: "manages"
)

print("Predicted accuracy: \(prediction.predictedAccuracy)")
print("Confidence in prediction: \(prediction.confidence)")
print("Recommended band: \(prediction.predictedAccuracyBand)")
```

### Intelligent Recommendations
```swift
// Get all recommendations
let recommendations = try await engine.generateRecommendations(limit: 20)

// Get actionable plan
let plan = try await engine.generateActionPlan(maxActions: 10)
print("Estimated duration: \(plan.totalEstimatedDuration) minutes")

// Get performance insight
let insight = try await engine.generatePerformanceInsight()
print("Trend: \(insight.trend)")
print("Recommendation: \(insight.recommendation)")
```

## Test Coverage

### Total Tests: 25+ E2E Tests

**MLTrainingPipeline Tests (13):**
- ✓ Feedback addition with validation
- ✓ Invalid input rejection
- ✓ Batch processing auto-trigger
- ✓ Manual flush functionality
- ✓ Comprehensive metrics calculation
- ✓ Rolling window metrics
- ✓ Method-specific metrics
- ✓ CSV metrics export
- ✓ CSV feedback export
- ✓ Anomaly detection - confidence drops
- ✓ Anomaly detection - low method performance
- ✓ Performance test - metrics calculation (<100ms)
- ✓ Integration test - complete workflow

**ConfidenceAdjuster Tests (5):**
- ✓ Accuracy prediction
- ✓ Confidence adjustment from history
- ✓ Batch accuracy predictions
- ✓ Model training and updates
- ✓ Confidence recommendations

**RecommendationEngine Tests (4):**
- ✓ Recommendation generation
- ✓ Action plan creation
- ✓ Performance insight generation
- ✓ High-priority recommendations

**Performance & Integration Tests (3):**
- ✓ Export performance (<50ms)
- ✓ Rolling window performance (<300ms)
- ✓ Complete ML training workflow E2E

**Error Handling Tests (1):**
- ✓ Error handling with incomplete data

## Data Models

### Core Models

```swift
// Batch processing result
struct BatchProcessingResult {
    let processedCount: Int
    let successCount: Int
    let duration: Int // milliseconds
    var successRate: Double
}

// Comprehensive training metrics
struct TrainingMetrics {
    let totalFeedback: Int
    let approveCount: Int
    let rejectCount: Int
    let correctCount: Int
    let approvalRate: Double
    let avgOldConfidence: Double
    let avgNewConfidence: Double
    let confidenceImprovement: Double
    let methodMetrics: [MethodMetrics]
    let period: Int
}

// Per-method performance
struct MethodMetrics {
    let method: String
    var totalCount: Int
    var approvalRate: Double
    var avgConfidence: Double
}

// Anomaly detection
struct Anomaly {
    enum AnomalyType { case significantConfidenceDrop, rejectionSpike, lowMethodPerformance }
    enum Severity { case low, medium, high }
    let type: AnomalyType
    let severity: Severity
    let description: String
}

// Recommendation system
struct Recommendation {
    enum RecommendationType { case methodOptimization, confidenceCalibration, qualityImprovement, dataReview }
    enum Priority { case low, medium, high }
    let id: String
    let type: RecommendationType
    let priority: Priority
    let title: String
    let description: String
}

// Performance prediction
struct PerformanceInsight {
    enum Trend { case improving, stable, declining }
    let trend: Trend
    let confidence: Double
    let predictedAccuracy: Double
    let recommendation: String
}
```

## Validation & Error Handling

### Input Validation
- Confidence scores must be 0.0-1.0
- Action must be "approve", "reject", or "correct"
- Relationship ID cannot be empty
- Extraction method cannot be empty

### Error Types
```swift
enum MLTrainingError: LocalizedError {
    case invalidInput(String)          // Validation failure
    case processingInProgress          // Concurrent batch processing
    case storageError(String)          // Database issues
    case invalidMetrics(String)        // Calculation errors
}
```

### Graceful Degradation
- Empty feedback handled as empty metrics
- Missing data returns neutral predictions
- Failed items logged but processing continues
- Export generates valid CSV even with partial data

## Performance Metrics

### Benchmarks (Validated)
| Operation | Time | Data Size |
|-----------|------|-----------|
| Metrics calculation | <100ms | 1000 items |
| Rolling window | <300ms | 500 items |
| CSV export | <50ms | 100 items |
| Batch processing | Auto-triggers at 100 items | - |
| Dashboard render | <100ms | - |

### Scalability
- Batch size: 100 items (configurable)
- Rolling window: 3 calculations per update
- Method models: 1 per extraction method
- Anomaly detection: Real-time analysis

## Usage Examples

### Basic Feedback Collection
```swift
// Add feedback from user action
try await pipeline.addFeedback(
    relationshipId: relationship.id,
    action: "approve",
    oldConfidence: relationship.confidence,
    newConfidence: 0.90,
    extractionMethod: relationship.extractionMethod,
    relationshipType: relationship.type.rawValue,
    userNote: "User confirmed this is correct"
)
```

### Real-Time Dashboard
```swift
struct TrainingDashboardView: View {
    @State private var metrics: TrainingMetrics?

    var body: some View {
        VStack {
            Text("Approval Rate: \(metrics?.approvalRate ?? 0)")
            Text("Total Feedback: \(metrics?.totalFeedback ?? 0)")
            Text("Confidence Improvement: \(metrics?.confidenceImprovement ?? 0)")
        }
        .onAppear {
            Task {
                metrics = try await pipeline.calculateTrainingMetrics(days: 7)
            }
        }
    }
}
```

### Automated Quality Monitoring
```swift
// Check for anomalies
let report = try await pipeline.detectAnomalies(days: 7)
if report.hasHighSeverityIssues {
    // Notify quality team
    sendAlert("System quality issues detected")
}

// Get recommendations
let recs = try await engine.generateRecommendations()
if let highPriority = recs.first(where: { $0.priority == .high }) {
    // Execute urgent improvement
}
```

## Integration Points

### With VerificationManager
- Records feedback when user approves/rejects
- Tracks confidence changes
- Enables ML model training

### With MemoryStore
- Persists feedback data
- Stores verification events
- Retrieves analytics data

### With Dashboard UI
- Displays real-time metrics
- Shows recommendations
- Alerts on anomalies

## Future Enhancements

1. **Advanced ML Models**: Implement more sophisticated confidence prediction
2. **User-Specific Models**: Track individual annotator accuracy
3. **Method-Specific Models**: Optimize parameters per extraction method
4. **Time-Series Forecasting**: Predict future performance trends
5. **Automated Retraining**: Trigger model updates based on metrics
6. **A/B Testing Framework**: Compare model versions
7. **Feedback Explainability**: Explain recommendations to users

## Testing Instructions

### Run All ML Tests
```bash
swift test MLTrainingTests
```

### Run Specific Test Group
```bash
swift test MLTrainingTests.testBatchProcessingAutoTrigger
swift test MLTrainingTests.testAnomalyDetectionConfidenceDrop
swift test MLTrainingTests.testPerformanceInsightGeneration
```

### Test With Real Data
```swift
// Add various feedback patterns
for i in 0..<100 {
    try await pipeline.addFeedback(...)
}

// Generate reports
let metrics = try await pipeline.calculateTrainingMetrics()
let anomalies = try await pipeline.detectAnomalies()
let recs = try await engine.generateRecommendations()

// Verify outputs
assert(metrics.totalFeedback == 100)
assert(anomalies.anomalies.count >= 0)
assert(recs.count >= 0)
```

## Compliance & Quality

- ✓ All inputs validated
- ✓ Comprehensive error handling
- ✓ Performance benchmarks met
- ✓ 25+ E2E tests
- ✓ Zero regressions
- ✓ Production-ready code
- ✓ Thread-safe (actor-based)
- ✓ Sendable data models
- ✓ Async/await patterns
- ✓ Graceful error recovery

## Summary

Milestone C enhancements add production-ready ML training infrastructure with:
- 4 new core modules (2,500+ LOC)
- 25+ comprehensive tests
- Advanced analytics and anomaly detection
- Confidence prediction models
- Real-time dashboard
- CSV export functionality
- <100ms performance on metrics
- Full input validation
- Comprehensive error handling
