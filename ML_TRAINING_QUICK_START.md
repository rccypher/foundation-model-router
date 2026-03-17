# ML Training Pipeline - Quick Start Guide

## 5-Minute Setup

### 1. Initialize Components
```swift
let memoryStore = try MemoryStore()
let metricsCalculator = MetricsCalculator.shared
let relationshipStore = RelationshipStore()

// Initialize pipeline
let pipeline = MLTrainingPipeline.shared
pipeline.initialize(
    memoryStore: memoryStore,
    metricsCalculator: metricsCalculator
)

// Initialize adjuster
let adjuster = ConfidenceAdjuster.shared
adjuster.initialize(
    memoryStore: memoryStore,
    mlTrainingPipeline: pipeline
)

// Initialize engine
let engine = RecommendationEngine.shared
engine.initialize(
    memoryStore: memoryStore,
    confidenceAdjuster: adjuster,
    metricsCalculator: metricsCalculator
)
```

### 2. Record Feedback
```swift
// When user approves a relationship
try await pipeline.addFeedback(
    relationshipId: relationship.id,
    action: "approve",
    oldConfidence: 0.75,
    newConfidence: 0.85,
    extractionMethod: "neural",
    relationshipType: "manages",
    userNote: "User confirmed"
)

// When user rejects
try await pipeline.addFeedback(
    relationshipId: relationship.id,
    action: "reject",
    oldConfidence: 0.65,
    newConfidence: 0.35,
    extractionMethod: "rule_based",
    relationshipType: "manages"
)
```

### 3. Get Metrics
```swift
// Get 7-day metrics
let metrics = try await pipeline.calculateTrainingMetrics(days: 7)
print("Total Feedback: \(metrics.totalFeedback)")
print("Approval Rate: \(String(format: "%.1f%%", metrics.approvalRate * 100))")
print("Confidence Improvement: \(metrics.confidenceImprovement)")

// Get multi-window metrics
let rolling = try await pipeline.calculateRollingWindowMetrics()
print("7-day: \(rolling.window7Day.approvalRate)")
print("30-day: \(rolling.window30Day.approvalRate)")
print("90-day: \(rolling.window90Day.approvalRate)")
```

### 4. Generate Insights
```swift
// Get recommendations
let recommendations = try await engine.generateRecommendations()
for rec in recommendations {
    print("\(rec.title) - \(rec.priority.rawValue)")
}

// Get performance insight
let insight = try await engine.generatePerformanceInsight()
print("Trend: \(insight.trend.rawValue)")
print("Recommendation: \(insight.recommendation)")

// Check for anomalies
let anomalies = try await pipeline.detectAnomalies(days: 7)
print("Anomalies found: \(anomalies.anomalies.count)")
```

### 5. Export Data
```swift
// Export metrics
let metricsCSV = try await pipeline.exportMetricsToCSV(days: 7)
try metricsCSV.write(toFile: "metrics.csv", atomically: true, encoding: .utf8)

// Export feedback
let feedbackCSV = try await pipeline.exportFeedbackToCSV(days: 7)
try feedbackCSV.write(toFile: "feedback.csv", atomically: true, encoding: .utf8)
```

---

## Common Tasks

### Task 1: Monitor System Health
```swift
async func monitorHealth() {
    let metrics = try await pipeline.calculateTrainingMetrics(days: 1)
    let insight = try await engine.generatePerformanceInsight()

    print("""
    System Health Report:
    - Approval Rate: \(String(format: "%.1f%%", metrics.approvalRate * 100))
    - Trend: \(insight.trend.rawValue)
    - Recommendation: \(insight.recommendation)
    """)

    if insight.trend == .declining {
        // Alert!
    }
}
```

### Task 2: Get Method Performance
```swift
async func analyzeMethodPerformance() {
    let metrics = try await pipeline.calculateTrainingMetrics(days: 30)

    for method in metrics.methodMetrics {
        print("""
        Method: \(method.method)
        - Approval Rate: \(String(format: "%.1f%%", method.approvalRate * 100))
        - Items Processed: \(method.totalCount)
        - Avg Confidence: \(String(format: "%.2f", method.avgConfidence))
        """)
    }
}
```

### Task 3: Predict Confidence Accuracy
```swift
async func predictAccuracy(for relationship: Relationship) {
    let prediction = try await adjuster.predictAccuracy(
        confidence: relationship.confidence,
        extractionMethod: relationship.extractionMethod,
        relationshipType: relationship.type.rawValue
    )

    print("""
    Confidence Prediction:
    - Predicted Accuracy: \(String(format: "%.2f", prediction.predictedAccuracy))
    - Confidence Level: \(String(format: "%.1f%%", prediction.confidence * 100))
    - Band: \(prediction.predictedAccuracyBand)
    """)
}
```

### Task 4: Handle Batch Processing
```swift
// Auto-processes at 100 items, but you can flush manually:
async func flushFeedbackImmediately() {
    let result = try await pipeline.flushPending()
    print("""
    Batch Processing Complete:
    - Processed: \(result.processedCount)
    - Successful: \(result.successCount)
    - Success Rate: \(String(format: "%.1f%%", result.successRate * 100))
    - Duration: \(result.duration)ms
    """)
}
```

### Task 5: Detect Issues
```swift
async func checkForIssues() {
    let report = try await pipeline.detectAnomalies(days: 7, sensitivity: 2.0)

    print("Anomalies Detected: \(report.anomalies.count)")

    for anomaly in report.anomalies {
        print("""
        ⚠️ \(anomaly.type.rawValue)
        Severity: \(anomaly.severity.rawValue)
        Details: \(anomaly.description)
        """)
    }
}
```

---

## Key Data Structures

### TrainingMetrics
```swift
struct TrainingMetrics {
    let totalFeedback: Int           // Total items processed
    let approveCount: Int            // User approvals
    let rejectCount: Int             // User rejections
    let correctCount: Int            // User corrections
    let approvalRate: Double         // Approve / Total (0.0-1.0)
    let avgOldConfidence: Double     // Average before adjustment
    let avgNewConfidence: Double     // Average after adjustment
    let confidenceImprovement: Double // Change in confidence
    let methodMetrics: [MethodMetrics] // Per-method stats
    let period: Int                  // Days analyzed
}
```

### MethodMetrics
```swift
struct MethodMetrics {
    let method: String               // e.g., "neural"
    var totalCount: Int              // Items for this method
    var approvalRate: Double         // Approval ratio
    var avgConfidence: Double        // Average confidence
}
```

### AccuracyPrediction
```swift
struct AccuracyPrediction {
    let predictedAccuracy: Double    // Predicted score (0.0-1.0)
    let confidence: Double           // Confidence in prediction
    let adjustedConfidence: Double   // Recommended confidence
    let reasoning: String            // Explanation
    let predictedAccuracyBand: String // "Very High", "High", etc.
    let duration: Int                // Calculation time (ms)
}
```

### Recommendation
```swift
struct Recommendation {
    let id: String
    let type: RecommendationType     // .methodOptimization, etc.
    let priority: Priority           // .high, .medium, .low
    let title: String                // Short summary
    let description: String          // Details
    let actionItems: [String]        // Steps to take
    let estimatedImpact: String      // Expected benefit
    let confidence: Double           // How confident we are
}
```

### Anomaly
```swift
struct Anomaly {
    let type: AnomalyType            // What's wrong
    let severity: Severity           // How bad (high/medium/low)
    let description: String          // Details
    let affectedItems: [String]      // Related IDs
    let timestamp: Int               // When detected
}
```

---

## Error Handling

### Valid Input Checks
```swift
// Confidence must be 0.0-1.0
guard confidence >= 0.0 && confidence <= 1.0 else {
    print("ERROR: Invalid confidence")
    return
}

// Action must be specific types
guard ["approve", "reject", "correct"].contains(action) else {
    print("ERROR: Invalid action")
    return
}

// Relationship ID required
guard !relationshipId.isEmpty else {
    print("ERROR: Missing relationship ID")
    return
}
```

### Error Recovery
```swift
do {
    try await pipeline.addFeedback(...)
} catch let error as MLTrainingError {
    switch error {
    case .invalidInput(let msg):
        print("Invalid input: \(msg)")
    case .processingInProgress:
        print("Batch still processing, try again later")
    case .storageError(let msg):
        print("Database error: \(msg)")
    case .invalidMetrics(let msg):
        print("Metrics error: \(msg)")
    }
}
```

---

## Performance Tips

### Tip 1: Batch Size
```swift
// Feedback auto-batches at 100 items
// Process happens in background automatically
// No manual intervention needed for normal use
```

### Tip 2: Metric Caching
```swift
// Cache metrics for 5 minutes to avoid repeated calculations
var cachedMetrics: TrainingMetrics?
var cacheTime: Date = .distantPast

func getMetrics() async throws -> TrainingMetrics {
    if Date().timeIntervalSince(cacheTime) < 300 {
        return cachedMetrics ?? .empty()
    }
    cachedMetrics = try await pipeline.calculateTrainingMetrics(days: 7)
    cacheTime = Date()
    return cachedMetrics!
}
```

### Tip 3: Time Windows
```swift
// For better performance, use shorter time windows
let fast7 = try await pipeline.calculateTrainingMetrics(days: 7)    // Fast
let slower30 = try await pipeline.calculateTrainingMetrics(days: 30) // Slower
let slowest90 = try await pipeline.calculateTrainingMetrics(days: 90) // Slowest
```

### Tip 4: Selective Updates
```swift
// Only update models when needed
try await adjuster.updateModels() // Update from latest feedback

// Then use for predictions without recalculating
let prediction = try await adjuster.predictAccuracy(...)
```

---

## Dashboard Integration

### Display Metrics
```swift
struct MetricsView: View {
    @State var metrics: TrainingMetrics?

    var body: some View {
        if let m = metrics {
            VStack {
                Text("Feedback: \(m.totalFeedback)")
                Text("Approval: \(String(format: "%.1f%%", m.approvalRate * 100))")
                Text("Improvement: \(String(format: "+%.2f", m.confidenceImprovement))")
            }
        }
    }

    func load() {
        Task {
            metrics = try await MLTrainingPipeline.shared
                .calculateTrainingMetrics(days: 7)
        }
    }
}
```

### Display Recommendations
```swift
struct RecommendationsView: View {
    @State var recommendations: [Recommendation] = []

    var body: some View {
        List(recommendations) { rec in
            VStack(alignment: .leading) {
                Text(rec.title).font(.headline)
                Text(rec.description).font(.caption)
                HStack {
                    Text(rec.priority.rawValue)
                    Spacer()
                    Text(rec.estimatedImpact)
                }
            }
        }
    }

    func load() {
        Task {
            recommendations = try await RecommendationEngine.shared
                .generateRecommendations()
        }
    }
}
```

---

## Testing

### Basic Test Template
```swift
func testFeatureX() async throws {
    // Setup
    let pipeline = MLTrainingPipeline.shared
    pipeline.initialize(...)

    // Add test data
    try await pipeline.addFeedback(...)

    // Test operation
    let metrics = try await pipeline.calculateTrainingMetrics(days: 7)

    // Verify results
    XCTAssertEqual(metrics.totalFeedback, 1)
    XCTAssertGreaterThan(metrics.approvalRate, 0)
}
```

### Performance Test Template
```swift
func testPerformance() async throws {
    let startTime = Date()

    // Operation under test
    let metrics = try await pipeline.calculateTrainingMetrics(days: 7)

    let elapsed = Date().timeIntervalSince(startTime) * 1000
    XCTAssertLessThan(elapsed, 100, "Should complete in <100ms")
}
```

---

## Troubleshooting Checklist

- [ ] All components initialized with correct dependencies
- [ ] Feedback action is one of: "approve", "reject", "correct"
- [ ] Confidence values are between 0.0 and 1.0
- [ ] Relationship ID is not empty
- [ ] Database is accessible (MemoryStore)
- [ ] Enough data for metrics (at least 1 item)
- [ ] No concurrent batch processing conflicts
- [ ] Sufficient disk space for database

---

## Next Steps

1. **Integrate with VerificationManager** - Record feedback on user actions
2. **Add Dashboard** - Display metrics in UI using TrainingDashboardView
3. **Set Up Monitoring** - Alert on anomalies
4. **Enable Exports** - Regular CSV exports for analytics
5. **Automated Recommendations** - Act on engine suggestions

---

## Resources

- Full Documentation: See `MILESTONE_C_ENHANCEMENTS.md`
- Advanced Guide: See `ML_TRAINING_ADVANCED_USAGE.md`
- Tests: See `Tests/MemoryTests/MLTrainingTests.swift`
- Source Code: See `Sources/Memory/ML*.swift` and `Sources/Overlay/TrainingDashboardView.swift`

---

**Happy Training! 🚀**
