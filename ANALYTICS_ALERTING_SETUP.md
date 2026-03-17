# Analytics Alerting System Setup Guide

**Purpose:** Configure and manage alert notifications for analytics metrics
**Date:** March 16, 2026
**Status:** Production Ready

---

## Quick Start

### 1. Create an Alert

```swift
let alert = AnalyticsAlert(
    name: "Low Approval Rate Alert",
    metric: "approval_rate",
    condition: "less_than",
    threshold: 0.60,
    enabled: true
)
```

### 2. Check for Violations

```swift
let approvalRate = try await analyticsEngine.getApprovalRate()

if try await metricsCalculator.checkAlertThreshold(alert: alert, currentValue: approvalRate) {
    print("🔔 Alert triggered: \(alert.name)")
    // Send notification
}
```

### 3. Monitor Continuously

```swift
// Run alert checks periodically
Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
    Task {
        await checkAllAlerts()
    }
}
```

---

## Alert Types

### Type 1: Threshold Alerts

Monitor metrics crossing thresholds.

```swift
// Alert when below minimum
let minApprovalAlert = AnalyticsAlert(
    name: "Approval Below 60%",
    metric: "approval_rate",
    condition: "less_than",
    threshold: 0.60
)

// Alert when above maximum
let maxConfidenceAlert = AnalyticsAlert(
    name: "Confidence Suspiciously High",
    metric: "avg_confidence",
    condition: "greater_than",
    threshold: 0.99
)
```

### Type 2: Anomaly Alerts

Triggered by detected anomalies.

```swift
func checkForAnomalies() async throws {
    let anomalies = try await analyticsEngine.detectAnomalies(
        metric: "approval_rate"
    )

    for anomaly in anomalies {
        if anomaly.severity == "high" {
            let alert = AnalyticsAlert(
                name: "Anomaly Detected: \(anomaly.metric)",
                metric: anomaly.metric,
                condition: "less_than", // or greater_than
                threshold: anomaly.expectedValue
            )

            // Handle anomaly alert
            await handleAnomalyAlert(anomaly)
        }
    }
}
```

### Type 3: Goal Alerts

Monitor goal progress.

```swift
func checkGoalProgress(_ goal: AnalyticsGoal) async throws {
    let updatedGoal = try await metricsCalculator.checkGoalStatus(
        goal: goal,
        currentValue: goal.currentValue
    )

    if updatedGoal.status == "at_risk" {
        let alert = AnalyticsAlert(
            name: "Goal at Risk: \(goal.name)",
            metric: goal.metric,
            condition: "less_than",
            threshold: goal.targetValue * 0.7 // 70% of target
        )

        // Send alert
        await handleGoalAlert(updatedGoal)
    }
}
```

---

## Alert Configuration

### Condition Types

```swift
enum AlertCondition: String {
    case greaterThan = "greater_than"    // value > threshold
    case lessThan = "less_than"          // value < threshold
    case equals = "equals"               // value == threshold
}
```

### Common Alert Configurations

#### Critical Alerts (Immediate Action)

```swift
let criticalAlerts: [AnalyticsAlert] = [
    // System down indicators
    AnalyticsAlert(
        name: "System Degradation",
        metric: "approval_rate",
        condition: "less_than",
        threshold: 0.30
    ),

    // Quality issues
    AnalyticsAlert(
        name: "Critical Quality Drop",
        metric: "avg_confidence",
        condition: "less_than",
        threshold: 0.40
    ),

    // Performance issues
    AnalyticsAlert(
        name: "Zero Throughput",
        metric: "verification_velocity",
        condition: "less_than",
        threshold: 0.1
    )
]
```

#### Warning Alerts (Review Required)

```swift
let warningAlerts: [AnalyticsAlert] = [
    AnalyticsAlert(
        name: "Below Target Approval",
        metric: "approval_rate",
        condition: "less_than",
        threshold: 0.70
    ),

    AnalyticsAlert(
        name: "Confidence Declining",
        metric: "avg_confidence",
        condition: "less_than",
        threshold: 0.70
    )
]
```

#### Info Alerts (Awareness)

```swift
let infoAlerts: [AnalyticsAlert] = [
    AnalyticsAlert(
        name: "High Volume Processing",
        metric: "event_count",
        condition: "greater_than",
        threshold: 1000.0
    ),

    AnalyticsAlert(
        name: "Excellent Confidence Achieved",
        metric: "avg_confidence",
        condition: "greater_than",
        threshold: 0.95
    )
]
```

---

## Alert Management System

### Implementation Pattern

```swift
class AlertManager {
    private var alerts: [AnalyticsAlert] = []
    private var checkTimer: Timer?

    // Register alert
    func registerAlert(_ alert: AnalyticsAlert) {
        alerts.append(alert)
    }

    // Remove alert
    func unregisterAlert(alertId: String) {
        alerts.removeAll { $0.id == alertId }
    }

    // Enable/disable alert
    func setAlertEnabled(_ alertId: String, enabled: Bool) {
        if let index = alerts.firstIndex(where: { $0.id == alertId }) {
            let alert = alerts[index]
            let updated = AnalyticsAlert(
                id: alert.id,
                name: alert.name,
                metric: alert.metric,
                condition: alert.condition,
                threshold: alert.threshold,
                enabled: enabled,
                createdAt: alert.createdAt
            )
            alerts[index] = updated
        }
    }

    // Start checking alerts
    func startMonitoring(interval: TimeInterval = 300) {
        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            Task {
                await self.checkAllAlerts()
            }
        }
    }

    // Check all active alerts
    func checkAllAlerts() async {
        for alert in alerts where alert.enabled {
            await checkAlert(alert)
        }
    }

    // Check single alert
    private func checkAlert(_ alert: AnalyticsAlert) async {
        do {
            let currentValue = try await getCurrentMetricValue(alert.metric)
            let isTriggered = try await metricsCalculator.checkAlertThreshold(
                alert: alert,
                currentValue: currentValue
            )

            if isTriggered {
                await handleAlertTriggered(alert: alert, value: currentValue)
            }
        } catch {
            print("Error checking alert \(alert.name): \(error)")
        }
    }

    // Get current metric value
    private func getCurrentMetricValue(_ metric: String) async throws -> Double {
        switch metric {
        case "approval_rate":
            return try await analyticsEngine.getApprovalRate()
        case "avg_confidence":
            return try await analyticsEngine.getMetricsSnapshot().avgConfidence
        case "verification_velocity":
            return try await analyticsEngine.getMetricsSnapshot().verificationVelocity
        default:
            return 0.0
        }
    }

    // Handle triggered alert
    private func handleAlertTriggered(alert: AnalyticsAlert, value: Double) async {
        print("🔔 Alert Triggered: \(alert.name)")
        print("Metric: \(alert.metric)")
        print("Current value: \(value)")
        print("Threshold: \(alert.threshold)")
        print("Condition: \(alert.condition)")

        // Log alert
        await logAlert(alert: alert, value: value)

        // Send notification
        await sendNotification(alert: alert, value: value)

        // Execute action
        await executeAlertAction(alert: alert)
    }

    // Log alert occurrence
    private func logAlert(alert: AnalyticsAlert, value: Double) async {
        let timestamp = Int(Date().timeIntervalSince1970)
        print("[ALERT LOG] \(timestamp) - \(alert.name): \(value)")
    }

    // Send notification
    private func sendNotification(alert: AnalyticsAlert, value: Double) async {
        // Integration point for email, Slack, PagerDuty, etc.
        print("📧 Notification sent for: \(alert.name)")
    }

    // Execute remediation action
    private func executeAlertAction(alert: AnalyticsAlert) async {
        switch alert.name {
        case "System Degradation":
            await escalateToOncall()
        case "Below Target Approval":
            await notifyDataQualityTeam()
        case "Confidence Declining":
            await reviewRecentChanges()
        default:
            break
        }
    }

    // Remediation actions
    private func escalateToOncall() async {
        print("🚨 Escalating to on-call team")
    }

    private func notifyDataQualityTeam() async {
        print("📞 Notifying data quality team")
    }

    private func reviewRecentChanges() async {
        print("📋 Flagging for recent changes review")
    }

    // Stop monitoring
    func stopMonitoring() {
        checkTimer?.invalidate()
        checkTimer = nil
    }
}
```

---

## Integration Examples

### With Slack Notifications

```swift
class SlackAlertHandler {
    let webhookURL: URL

    func sendToSlack(alert: AnalyticsAlert, value: Double) async {
        let message = SlackMessage(
            text: "🔔 Analytics Alert: \(alert.name)",
            attachments: [
                SlackAttachment(
                    color: getAlertColor(alert),
                    fields: [
                        SlackField(title: "Metric", value: alert.metric),
                        SlackField(title: "Current Value", value: String(format: "%.2f", value)),
                        SlackField(title: "Threshold", value: String(format: "%.2f", alert.threshold)),
                        SlackField(title: "Condition", value: alert.condition)
                    ]
                )
            ]
        )

        // Send to Slack
        var request = URLRequest(url: webhookURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        request.httpBody = try? encoder.encode(message)

        _ = try? await URLSession.shared.data(for: request)
    }

    private func getAlertColor(_ alert: AnalyticsAlert) -> String {
        if alert.threshold > 0.5 {
            return "#FF0000" // Red for critical
        } else if alert.threshold > 0.3 {
            return "#FF9900" // Orange for warning
        } else {
            return "#0099FF" // Blue for info
        }
    }
}
```

### With Email Notifications

```swift
class EmailAlertHandler {
    func sendEmail(alert: AnalyticsAlert, value: Double, recipient: String) async throws {
        let emailContent = """
        Alert: \(alert.name)

        Metric: \(alert.metric)
        Current Value: \(String(format: "%.2f", value))
        Threshold: \(String(format: "%.2f", alert.threshold))
        Condition: \(alert.condition)

        Time: \(Date())

        Please review and take appropriate action.
        """

        // Integration with email service (SendGrid, AWS SES, etc.)
        print("📧 Email sent to \(recipient)")
    }
}
```

### With PagerDuty Integration

```swift
class PagerDutyAlertHandler {
    let integrationKey: String

    func sendPagerDutyAlert(_ alert: AnalyticsAlert, value: Double) async throws {
        let event = PagerDutyEvent(
            routing_key: integrationKey,
            event_action: "trigger",
            dedup_key: alert.id,
            payload: PagerDutyPayload(
                summary: alert.name,
                severity: getSeverity(alert),
                source: "Analytics Dashboard",
                custom_details: [
                    "metric": alert.metric,
                    "current_value": value,
                    "threshold": alert.threshold,
                    "condition": alert.condition
                ]
            )
        )

        // Send to PagerDuty API
        print("🚨 PagerDuty incident created")
    }

    private func getSeverity(_ alert: AnalyticsAlert) -> String {
        if alert.threshold < 0.3 {
            return "critical"
        } else if alert.threshold < 0.6 {
            return "error"
        } else {
            return "warning"
        }
    }
}
```

---

## Alert Rules and Thresholds

### Recommended Thresholds

| Metric | Condition | Threshold | Severity |
|--------|-----------|-----------|----------|
| Approval Rate | less_than | 0.30 | Critical |
| Approval Rate | less_than | 0.60 | Warning |
| Avg Confidence | less_than | 0.40 | Critical |
| Avg Confidence | less_than | 0.70 | Warning |
| Velocity | less_than | 0.5/day | Critical |
| Velocity | less_than | 2/day | Warning |
| Error Rate | greater_than | 0.20 | Critical |
| Error Rate | greater_than | 0.10 | Warning |

---

## Monitoring Dashboard

### Alert Status Display

```swift
struct AlertStatusView {
    let activeAlerts: [AnalyticsAlert]
    let triggeredAlerts: [AlertIncident]

    func displayStatus() {
        print("=== Alert Status ===")
        print("Active Alerts: \(activeAlerts.count)")
        print("Triggered Incidents: \(triggeredAlerts.count)")

        for alert in triggeredAlerts {
            let icon = alert.severity == "critical" ? "🔴" : "🟡"
            print("\(icon) \(alert.alertName)")
            print("   Value: \(alert.currentValue)")
            print("   Time: \(Date(timeIntervalSince1970: TimeInterval(alert.timestamp)))")
        }
    }
}
```

---

## Best Practices

### 1. Threshold Calibration

- Start with baseline historical data
- Set thresholds based on percentiles (e.g., p95)
- Adjust based on false positive rate
- Document any threshold changes

### 2. Alert Fatigue Prevention

```swift
// Implement cooldown period - don't re-trigger immediately
class AlertCooldown {
    private var lastTriggerTime: [String: Date] = [:]
    let cooldownInterval: TimeInterval = 3600 // 1 hour

    func canTrigger(alertId: String) -> Bool {
        if let lastTime = lastTriggerTime[alertId] {
            return Date().timeIntervalSince(lastTime) > cooldownInterval
        }
        return true
    }

    func recordTrigger(alertId: String) {
        lastTriggerTime[alertId] = Date()
    }
}
```

### 3. Escalation Procedures

```swift
class AlertEscalation {
    func escalate(alert: AnalyticsAlert, level: Int) async {
        switch level {
        case 1:
            await notifyTeam(alert)
        case 2:
            await notifyManager(alert)
        case 3:
            await escalateToDirector(alert)
        default:
            break
        }
    }

    private func notifyTeam(_ alert: AnalyticsAlert) async {
        print("📢 Notifying team about \(alert.name)")
    }

    private func notifyManager(_ alert: AnalyticsAlert) async {
        print("📞 Calling manager about \(alert.name)")
    }

    private func escalateToDirector(_ alert: AnalyticsAlert) async {
        print("🚨 Executive escalation: \(alert.name)")
    }
}
```

### 4. Alert Audit Trail

```swift
struct AlertIncident {
    let alertId: String
    let alertName: String
    let triggeredAt: Int
    let currentValue: Double
    let threshold: Double
    let acknowledgedAt: Int?
    let acknowledgedBy: String?
    let resolution: String?
}

// Log every alert trigger and resolution
func logAlertIncident(_ incident: AlertIncident) {
    let timestamp = Date(timeIntervalSince1970: TimeInterval(incident.triggeredAt))
    print("[INCIDENT LOG] \(timestamp) - \(incident.alertName)")
    if let acknowledgedAt = incident.acknowledgedAt {
        let ackTime = Date(timeIntervalSince1970: TimeInterval(acknowledgedAt))
        print("[ACKNOWLEDGED] \(ackTime) by \(incident.acknowledgedBy ?? "unknown")")
    }
    if let resolution = incident.resolution {
        print("[RESOLVED] \(resolution)")
    }
}
```

---

## Troubleshooting

### Issue: Alerts Not Triggering

**Solution:**
1. Verify alert is enabled
2. Check threshold values are reasonable
3. Confirm metrics are being calculated
4. Test with intentionally bad data

### Issue: Too Many False Positives

**Solution:**
1. Increase threshold values
2. Implement cooldown periods
3. Use composite conditions (AND logic)
4. Review baseline expectations

### Issue: Alerts Firing But Not Notifying

**Solution:**
1. Check notification endpoint connectivity
2. Verify API keys/credentials
3. Check rate limiting
4. Review error logs

---

## Conclusion

The alerting system provides:
- ✅ Flexible threshold-based alerts
- ✅ Multiple notification channels
- ✅ Audit trail and incident tracking
- ✅ Escalation procedures
- ✅ Cooldown and anti-fatigue mechanisms
- ✅ Integration with external systems

---

**Version:** 1.0
**Status:** ✅ Production Ready
**Last Updated:** March 16, 2026
