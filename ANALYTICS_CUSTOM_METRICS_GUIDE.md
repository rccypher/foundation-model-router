# Custom Metrics Guide - Analytics Dashboard

**Purpose:** Define and implement custom metrics for specialized analytics needs
**Date:** March 16, 2026

---

## Overview

This guide shows how to create, calculate, and track custom metrics beyond the standard approval rate, confidence, and velocity metrics.

---

## Table of Contents

1. [Creating Custom Metrics](#creating-custom-metrics)
2. [Data Collection Patterns](#data-collection-patterns)
3. [Calculation Strategies](#calculation-strategies)
4. [Common Custom Metrics](#common-custom-metrics)
5. [Storage and Retrieval](#storage-and-retrieval)
6. [Examples](#examples)

---

## Creating Custom Metrics

### Step 1: Define the Metric

Specify what you want to measure:

```swift
let metric = CustomMetricDefinition(
    name: "Average Review Time",
    unit: "minutes",
    category: "efficiency",
    description: "Average time spent reviewing a relationship"
)
```

### Step 2: Collect Supporting Data

Add metadata when collecting events:

```swift
let startTime = Date()

// ... user reviews relationship ...

let reviewDuration = Date().timeIntervalSince(startTime)

await analyticsCollector.collectUserBehavior(
    action: "review",
    duration: reviewDuration,
    metadata: [
        "relationship_id": .string("rel-123"),
        "relationship_type": .string("manages"),
        "confidence": .double(0.85),
        "review_completed": .bool(true)
    ]
)
```

### Step 3: Calculate the Metric

```swift
extension AnalyticsEngine {
    public func getAverageReviewTime(timeframe: TimeInterval = 86400.0) async throws -> Double {
        guard let store = memoryStore else { return 0.0 }

        let events = try await store.getAnalyticsEvents(
            eventType: "user_behavior",
            since: Date(timeIntervalSinceNow: -timeframe)
        )

        let reviewEvents = events.filter { $0.action == "review" }
        guard !reviewEvents.isEmpty else { return 0.0 }

        let durations = reviewEvents.compactMap { event -> Double? in
            if let meta = event.metadata,
               let durValue = meta["duration"],
               case .double(let dur) = durValue {
                return dur / 60.0 // Convert to minutes
            }
            return nil
        }

        guard !durations.isEmpty else { return 0.0 }
        return durations.reduce(0, +) / Double(durations.count)
    }
}
```

### Step 4: Monitor and Report

```swift
let avgReviewTime = try await analyticsEngine.getAverageReviewTime()
print("Average review time: \(String(format: "%.1f", avgReviewTime)) minutes")

// Set a goal
let goal = AnalyticsGoal(
    name: "Reduce Review Time to 5 Minutes",
    metric: "avg_review_time",
    targetValue: 5.0,
    currentValue: avgReviewTime,
    deadline: Int(Date(timeIntervalSinceNow: 604800).timeIntervalSince1970)
)
```

---

## Data Collection Patterns

### Pattern 1: Duration-Based Metrics

```swift
// Collect action with duration
let startTime = Date()

// ... perform action ...

let duration = Date().timeIntervalSince(startTime)

await analyticsCollector.collectUserBehavior(
    action: "verify",
    duration: duration,
    metadata: [
        "item_count": .int(5),
        "success_rate": .double(0.8)
    ]
)

// Calculate: Average duration, throughput per hour, etc.
```

### Pattern 2: State-Based Metrics

```swift
// Collect state transitions
await analyticsCollector.collectVerificationEvent(
    action: "reject",
    relationshipId: "rel-123",
    metadata: [
        "reason": .string("low_confidence"),
        "original_confidence": .double(0.45),
        "recommended_confidence": .double(0.60)
    ]
)

// Calculate: Rejection reasons, confidence gaps, etc.
```

### Pattern 3: Comparative Metrics

```swift
// Collect before and after values
await analyticsCollector.collectExtractionMethodPerformance(
    method: "ai_inference_v2",
    success: true,
    confidence: 0.92,
    metadata: [
        "previous_confidence": .double(0.85),
        "improvement": .double(0.07),
        "model_version": .string("v2.1")
    ]
)

// Calculate: Improvement percentage, version comparison, etc.
```

### Pattern 4: Categorical Metrics

```swift
// Collect with category tags
await analyticsCollector.collectVerificationEvent(
    action: "approve",
    relationshipId: "rel-123",
    metadata: [
        "category": .string("financial"),
        "subcategory": .string("investment"),
        "complexity": .string("high"),
        "manual_review_required": .bool(false)
    ]
)

// Calculate: Category-specific approval rates, complexity analysis, etc.
```

---

## Calculation Strategies

### Strategy 1: Aggregation

```swift
// Sum, average, min, max calculations
func getMetricAggregates(
    _ values: [Double]
) -> (sum: Double, avg: Double, min: Double, max: Double) {
    let sum = values.reduce(0, +)
    let avg = values.isEmpty ? 0 : sum / Double(values.count)
    let min = values.min() ?? 0
    let max = values.max() ?? 0
    return (sum, avg, min, max)
}
```

### Strategy 2: Trending

```swift
// Compare values over time
func calculateTrend(_ values: [Double]) -> String {
    guard values.count >= 2 else { return "stable" }

    let firstHalf = values.prefix(values.count / 2)
    let secondHalf = values.suffix(values.count / 2)

    let firstAvg = firstHalf.reduce(0, +) / Double(firstHalf.count)
    let secondAvg = secondHalf.reduce(0, +) / Double(secondHalf.count)

    let change = ((secondAvg - firstAvg) / firstAvg) * 100

    if change > 10 { return "up" }
    if change < -10 { return "down" }
    return "stable"
}
```

### Strategy 3: Ratios

```swift
// Calculate proportions and percentages
func getMetricRatio(
    numerator: Int,
    denominator: Int
) -> Double {
    guard denominator > 0 else { return 0.0 }
    return Double(numerator) / Double(denominator)
}
```

### Strategy 4: Conditional Metrics

```swift
// Count based on conditions
func countByCondition(
    events: [AnalyticsEvent],
    predicate: (AnalyticsEvent) -> Bool
) -> Int {
    return events.filter(predicate).count
}
```

---

## Common Custom Metrics

### 1. Resolution Time

**Definition:** Time from issue creation to resolution

```swift
func getResolutionTime(relationshipId: String) async throws -> Double? {
    let events = try await memoryStore?.getAnalyticsEvents(
        eventType: "verification",
        relationshipId: relationshipId
    ) ?? []

    guard let firstEvent = events.last,
          let lastEvent = events.first else { return nil }

    let timeDiff = Double(lastEvent.timestamp - firstEvent.timestamp)
    return timeDiff / 3600.0 // Convert to hours
}
```

### 2. Rework Rate

**Definition:** Percentage of items requiring revision

```swift
func getReworkRate(timeframe: TimeInterval = 86400.0) async throws -> Double {
    guard let store = memoryStore else { return 0.0 }

    let events = try await store.getAnalyticsEvents(
        eventType: "verification",
        since: Date(timeIntervalSinceNow: -timeframe)
    )

    let reworkCount = events.filter { $0.action == "reject" }.count
    guard !events.isEmpty else { return 0.0 }

    return Double(reworkCount) / Double(events.count)
}
```

### 3. Accuracy by Method

**Definition:** Approval rate per extraction method

```swift
func getAccuracyByMethod(_ method: String) async throws -> Double {
    guard let store = memoryStore else { return 0.0 }

    let events = try await store.getAnalyticsEvents(eventType: "verification")

    let methodEvents = events.filter { event in
        if let meta = event.metadata,
           let methodValue = meta["extraction_method"],
           case .string(let eventMethod) = methodValue {
            return eventMethod == method
        }
        return false
    }

    guard !methodEvents.isEmpty else { return 0.0 }
    let approved = methodEvents.filter { $0.action == "approve" }.count
    return Double(approved) / Double(methodEvents.count)
}
```

### 4. Volume Growth Rate

**Definition:** Change in verification volume over time

```swift
func getVolumeGrowthRate(days: Int = 7) async throws -> Double {
    let calendar = Calendar.current
    let endDate = Date()
    let startDate = calendar.date(byAdding: .day, value: -days, to: endDate)!
    let midDate = calendar.date(byAdding: .day, value: -days/2, to: endDate)!

    guard let store = memoryStore else { return 0.0 }

    let firstHalf = try await store.getAnalyticsEvents(
        eventType: "verification",
        since: startDate,
        until: midDate
    )

    let secondHalf = try await store.getAnalyticsEvents(
        eventType: "verification",
        since: midDate,
        until: endDate
    )

    guard !firstHalf.isEmpty else { return 0.0 }

    return (Double(secondHalf.count) - Double(firstHalf.count)) / Double(firstHalf.count) * 100
}
```

### 5. Quality Score (Composite Metric)

**Definition:** Combined score from multiple factors

```swift
struct QualityScore {
    let approvalRate: Double
    let confidenceScore: Double
    let reworkRate: Double
    let overallScore: Double
}

func calculateQualityScore() async throws -> QualityScore {
    let approvalRate = try await analyticsEngine.getApprovalRate()
    let confidence = try await analyticsEngine.getMetricsSnapshot().avgConfidence
    let reworkRate = try await getReworkRate()

    // Weighted combination: 50% approval, 30% confidence, 20% low rework
    let overall = (approvalRate * 0.5) + (confidence * 0.3) + ((1.0 - reworkRate) * 0.2)

    return QualityScore(
        approvalRate: approvalRate,
        confidenceScore: confidence,
        reworkRate: reworkRate,
        overallScore: overall
    )
}
```

---

## Storage and Retrieval

### Storing Custom Metrics

```swift
// Use metadata to store custom values
struct CustomMetricValue {
    let name: String
    let value: Double
    let timestamp: Int
    let metadata: [String: AnyCodable]

    func toAnyCodable() -> [String: AnyCodable] {
        return [
            "metric_name": .string(name),
            "value": .double(value),
            "timestamp": .int(timestamp)
        ]
    }
}

// Store as part of verification event
let metric = CustomMetricValue(
    name: "review_time",
    value: 12.5,
    timestamp: Int(Date().timeIntervalSince1970),
    metadata: [:]
)

await analyticsCollector.collectUserBehavior(
    action: "review",
    duration: metric.value,
    metadata: metric.toAnyCodable()
)
```

### Retrieving Custom Metrics

```swift
// Query by custom metadata
func getCustomMetricValues(
    name: String,
    timeframe: TimeInterval
) async throws -> [Double] {
    guard let store = memoryStore else { return [] }

    let events = try await store.getAnalyticsEvents(
        eventType: "user_behavior",
        since: Date(timeIntervalSinceNow: -timeframe)
    )

    return events.compactMap { event in
        if let meta = event.metadata,
           let nameValue = meta["metric_name"],
           case .string(let metricName) = nameValue,
           metricName == name,
           let value = meta["value"],
           case .double(let doubleValue) = value {
            return doubleValue
        }
        return nil
    }
}
```

---

## Examples

### Example 1: Confidence Distribution

```swift
// Find percentage of relationships in each confidence bucket
func getConfidenceDistribution() async throws -> [String: Int] {
    guard let store = relationshipStore else { return [:] }

    let relationships = try await store.getAllRelationships()

    var distribution: [String: Int] = [
        "very_low": 0,    // < 0.3
        "low": 0,         // 0.3-0.5
        "medium": 0,      // 0.5-0.7
        "high": 0,        // 0.7-0.9
        "very_high": 0    // >= 0.9
    ]

    for rel in relationships {
        switch rel.confidence {
        case ..<0.3: distribution["very_low"]! += 1
        case 0.3..<0.5: distribution["low"]! += 1
        case 0.5..<0.7: distribution["medium"]! += 1
        case 0.7..<0.9: distribution["high"]! += 1
        default: distribution["very_high"]! += 1
        }
    }

    return distribution
}
```

### Example 2: Performance by Relationship Type

```swift
struct RelationshipTypeMetrics {
    let type: String
    let approvalRate: Double
    let avgConfidence: Double
    let volumeCount: Int
}

func getMetricsByRelationshipType() async throws -> [RelationshipTypeMetrics] {
    guard let store = relationshipStore else { return [] }

    let distribution = try await store.getRelationshipTypeDistribution()

    var metrics: [RelationshipTypeMetrics] = []

    for (type, count) in distribution {
        let approvalRate = try await analyticsEngine.getApprovalRateByType(type: type)
        let relationships = try await store.getAllRelationships()
        let typeRels = relationships.filter { String(describing: $0.type) == type }
        let avgConf = typeRels.isEmpty ? 0.0 : typeRels.map { $0.confidence }.reduce(0, +) / Double(typeRels.count)

        metrics.append(RelationshipTypeMetrics(
            type: type,
            approvalRate: approvalRate,
            avgConfidence: avgConf,
            volumeCount: count
        ))
    }

    return metrics.sorted { $0.approvalRate > $1.approvalRate }
}
```

### Example 3: Time-Based Variation

```swift
func getMetricsByHourOfDay() async throws -> [Int: Double] {
    guard let store = memoryStore else { return [:] }

    let events = try await store.getAnalyticsEvents(eventType: "verification")

    var hourlyMetrics: [Int: (approved: Int, total: Int)] = [:]

    for event in events {
        let date = Date(timeIntervalSince1970: TimeInterval(event.timestamp))
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)

        var stats = hourlyMetrics[hour] ?? (0, 0)
        stats.total += 1
        if event.action == "approve" {
            stats.approved += 1
        }
        hourlyMetrics[hour] = stats
    }

    var result: [Int: Double] = [:]
    for (hour, stats) in hourlyMetrics {
        result[hour] = Double(stats.approved) / Double(stats.total)
    }

    return result.sorted { $0.key < $1.key }
}
```

### Example 4: Benchmarking Against Baselines

```swift
struct BenchmarkResult {
    let metric: String
    let currentValue: Double
    let baselineValue: Double
    let performanceChange: Double // percentage
    let status: String // "exceeding", "meeting", "below"
}

func benchmarkAgainstBaseline(
    metric: String,
    baselineValue: Double
) async throws -> BenchmarkResult {
    let currentValue: Double

    switch metric {
    case "approval_rate":
        currentValue = try await analyticsEngine.getApprovalRate()
    case "avg_confidence":
        currentValue = try await analyticsEngine.getMetricsSnapshot().avgConfidence
    default:
        currentValue = 0.0
    }

    let change = ((currentValue - baselineValue) / baselineValue) * 100
    let status = currentValue >= baselineValue ? "exceeding" : "below"

    return BenchmarkResult(
        metric: metric,
        currentValue: currentValue,
        baselineValue: baselineValue,
        performanceChange: change,
        status: status
    )
}
```

---

## Best Practices for Custom Metrics

1. **Be Specific:** Define metrics clearly with units and time periods
2. **Collect Context:** Include metadata to understand the "why"
3. **Validate Data:** Ensure collected data is accurate and consistent
4. **Set Baselines:** Know what normal looks like before detecting anomalies
5. **Document:** Keep track of metric definitions and calculation methods
6. **Regular Review:** Audit metrics to ensure they remain relevant
7. **Combine Metrics:** Use composite metrics for comprehensive assessment

---

## Troubleshooting Custom Metrics

| Issue | Cause | Solution |
|-------|-------|----------|
| Empty results | No data collected | Verify metadata is included in events |
| Incorrect calculations | Wrong filter conditions | Check event filtering logic |
| Performance issues | Too many events | Implement time filtering |
| Missing categories | Incomplete data | Add metadata to all relevant events |

---

**Version:** 1.0
**Status:** ✅ Complete
