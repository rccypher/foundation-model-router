//
//  AnalyticsDashboardView.swift
//  Foundation Model Router
//
//  Real-time analytics dashboard for verification workflow.
//  Part of Milestone E: Analytics Dashboard.
//

import Foundation

#if canImport(AppKit)
import AppKit

/// Analytics dashboard view for macOS
public class AnalyticsDashboardViewController: NSViewController {
    private let analyticsEngine = AnalyticsEngine.shared
    private let metricsCalculator = MetricsCalculator.shared
    private var updateTimer: Timer?
    private var metricsSnapshot: MetricsSnapshot?
    private var insights: [Insight] = []
    private var lastRenderTime: Int = 0 // Track render performance

    // MARK: - UI Components
    private let containerView = NSView()
    private let titleLabel = NSTextField()
    private let statusIndicator = NSView()
    private let metricsGrid = NSView()
    private let chartsContainer = NSView()
    private let insightsPanel = NSView()

    // Metric labels
    private let pendingCountLabel = NSTextField()
    private let verifiedCountLabel = NSTextField()
    private let approvalRateLabel = NSTextField()
    private let avgConfidenceLabel = NSTextField()
    private let velocityLabel = NSTextField()

    // Chart containers
    private let approvalRateChartView = NSView()
    private let confidenceTrendChartView = NSView()
    private let relTypeDistributionView = NSView()

    // Insights
    private let insightsStackView = NSStackView()

    public override func loadView() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(calibratedRed: 0.98, green: 0.98, blue: 0.98, alpha: 1.0).cgColor
        self.view = view

        setupUI()
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        startMetricsUpdate()
        refreshMetrics()
    }

    deinit {
        updateTimer?.invalidate()
    }

    // MARK: - UI Setup

    private func setupUI() {
        guard let containerView = self.view else { return }

        // Title
        setupTitleLabel()
        containerView.addSubview(titleLabel)

        // Status indicator
        statusIndicator.wantsLayer = true
        statusIndicator.layer?.cornerRadius = 6
        statusIndicator.frame = NSRect(x: 20, y: 650, width: 12, height: 12)
        containerView.addSubview(statusIndicator)

        // Metrics grid
        setupMetricsGrid()
        containerView.addSubview(metricsGrid)

        // Charts
        setupCharts()
        containerView.addSubview(chartsContainer)

        // Insights
        setupInsights()
        containerView.addSubview(insightsPanel)
    }

    private func setupTitleLabel() {
        titleLabel.stringValue = "Analytics Dashboard"
        titleLabel.font = NSFont.systemFont(ofSize: 24, weight: .bold)
        titleLabel.isEditable = false
        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.frame = NSRect(x: 20, y: 660, width: 300, height: 30)
    }

    private func setupMetricsGrid() {
        metricsGrid.frame = NSRect(x: 20, y: 490, width: 860, height: 150)
        metricsGrid.wantsLayer = true
        metricsGrid.layer?.backgroundColor = NSColor.white.cgColor
        metricsGrid.layer?.cornerRadius = 8
        metricsGrid.layer?.borderWidth = 1
        metricsGrid.layer?.borderColor = NSColor.lightGray.cgColor

        // Setup metric display labels
        let metrics = [
            (label: "Pending", view: pendingCountLabel),
            (label: "Verified", view: verifiedCountLabel),
            (label: "Approval Rate", view: approvalRateLabel),
            (label: "Avg Confidence", view: avgConfidenceLabel),
            (label: "Velocity", view: velocityLabel)
        ]

        let columnWidth = 860 / 5
        var xPosition = 10

        for (index, (label, view)) in metrics.enumerated() {
            // Label
            let labelField = NSTextField()
            labelField.stringValue = label
            labelField.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            labelField.isEditable = false
            labelField.isBezeled = false
            labelField.drawsBackground = false
            labelField.textColor = NSColor.gray
            labelField.frame = NSRect(
                x: xPosition,
                y: 100,
                width: columnWidth,
                height: 20
            )
            metricsGrid.addSubview(labelField)

            // Value
            view.stringValue = "---"
            view.font = NSFont.systemFont(ofSize: 20, weight: .bold)
            view.isEditable = false
            view.isBezeled = false
            view.drawsBackground = false
            view.frame = NSRect(
                x: xPosition,
                y: 50,
                width: columnWidth,
                height: 40
            )
            metricsGrid.addSubview(view)

            xPosition += columnWidth
        }
    }

    private func setupCharts() {
        chartsContainer.frame = NSRect(x: 20, y: 200, width: 860, height: 270)
        chartsContainer.wantsLayer = true
        chartsContainer.layer?.backgroundColor = NSColor.white.cgColor
        chartsContainer.layer?.cornerRadius = 8
        chartsContainer.layer?.borderWidth = 1
        chartsContainer.layer?.borderColor = NSColor.lightGray.cgColor

        // Approval rate chart
        let chartLabel = NSTextField()
        chartLabel.stringValue = "Approval Rate Trend"
        chartLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        chartLabel.isEditable = false
        chartLabel.isBezeled = false
        chartLabel.drawsBackground = false
        chartLabel.frame = NSRect(x: 15, y: 240, width: 300, height: 20)
        chartsContainer.addSubview(chartLabel)

        approvalRateChartView.frame = NSRect(x: 15, y: 50, width: 400, height: 180)
        approvalRateChartView.wantsLayer = true
        approvalRateChartView.layer?.backgroundColor = NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.95, alpha: 1.0).cgColor
        approvalRateChartView.layer?.cornerRadius = 4
        chartsContainer.addSubview(approvalRateChartView)

        // Confidence trend
        let confLabel = NSTextField()
        confLabel.stringValue = "Confidence Trend"
        confLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        confLabel.isEditable = false
        confLabel.isBezeled = false
        confLabel.drawsBackground = false
        confLabel.frame = NSRect(x: 440, y: 240, width: 300, height: 20)
        chartsContainer.addSubview(confLabel)

        confidenceTrendChartView.frame = NSRect(x: 440, y: 50, width: 400, height: 180)
        confidenceTrendChartView.wantsLayer = true
        confidenceTrendChartView.layer?.backgroundColor = NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.95, alpha: 1.0).cgColor
        confidenceTrendChartView.layer?.cornerRadius = 4
        chartsContainer.addSubview(confidenceTrendChartView)
    }

    private func setupInsights() {
        insightsPanel.frame = NSRect(x: 20, y: 20, width: 860, height: 160)
        insightsPanel.wantsLayer = true
        insightsPanel.layer?.backgroundColor = NSColor.white.cgColor
        insightsPanel.layer?.cornerRadius = 8
        insightsPanel.layer?.borderWidth = 1
        insightsPanel.layer?.borderColor = NSColor.lightGray.cgColor

        let titleField = NSTextField()
        titleField.stringValue = "Insights"
        titleField.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        titleField.isEditable = false
        titleField.isBezeled = false
        titleField.drawsBackground = false
        titleField.frame = NSRect(x: 15, y: 130, width: 200, height: 20)
        insightsPanel.addSubview(titleField)

        insightsStackView.orientation = .vertical
        insightsStackView.distribution = .fillProportionally
        insightsStackView.frame = NSRect(x: 15, y: 10, width: 830, height: 110)
        insightsPanel.addSubview(insightsStackView)
    }

    // MARK: - Metrics Update

    private func startMetricsUpdate() {
        updateTimer?.invalidate()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.refreshMetrics()
        }
    }

    private func refreshMetrics() {
        Task {
            do {
                let renderStart = Date()

                // Get metrics snapshot
                let snapshot = try await analyticsEngine.getMetricsSnapshot()
                self.metricsSnapshot = snapshot

                // Get insights
                let insights = try await analyticsEngine.generateInsights()
                self.insights = insights

                // Update UI on main thread with optimized rendering
                DispatchQueue.main.async {
                    let updateStart = Date()

                    // Use CATransaction for smooth rendering
                    CATransaction.begin()
                    CATransaction.setCompletionBlock {
                        self.lastRenderTime = Int(Date().timeIntervalSince(updateStart) * 1000)
                    }

                    self.updateMetricsDisplay(snapshot)
                    self.updateInsightsDisplay(insights)
                    self.updateCharts()
                    self.updateStatusIndicator()

                    CATransaction.commit()
                }
            } catch {
                print("Error refreshing analytics: \(error)")
            }
        }
    }

    /// Get last dashboard render time in milliseconds
    public func getLastRenderTime() -> Int {
        return lastRenderTime
    }

    private func updateMetricsDisplay(_ snapshot: MetricsSnapshot) {
        pendingCountLabel.stringValue = "\(snapshot.pendingCount)"
        verifiedCountLabel.stringValue = "\(snapshot.verifiedCount)"
        approvalRateLabel.stringValue = String(format: "%.1f%%", snapshot.approvalRate * 100)
        avgConfidenceLabel.stringValue = String(format: "%.2f", snapshot.avgConfidence)
        velocityLabel.stringValue = String(format: "%.1f/day", snapshot.verificationVelocity)
    }

    private func updateInsightsDisplay(_ insights: [Insight]) {
        insightsStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for insight in insights.prefix(3) {
            let insightView = createInsightView(insight)
            insightsStackView.addArrangedSubview(insightView)
        }
    }

    private func createInsightView(_ insight: Insight) -> NSView {
        let container = NSView()
        container.frame.size.height = 35

        let titleField = NSTextField()
        titleField.stringValue = insight.title
        titleField.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleField.isEditable = false
        titleField.isBezeled = false
        titleField.drawsBackground = false
        titleField.frame = NSRect(x: 0, y: 15, width: 200, height: 16)
        container.addSubview(titleField)

        let descField = NSTextField()
        descField.stringValue = insight.description
        descField.font = NSFont.systemFont(ofSize: 11)
        descField.isEditable = false
        descField.isBezeled = false
        descField.drawsBackground = false
        descField.textColor = NSColor.gray
        descField.frame = NSRect(x: 210, y: 15, width: 400, height: 16)
        container.addSubview(descField)

        let trendField = NSTextField()
        trendField.stringValue = insight.trend.uppercased()
        trendField.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        trendField.isEditable = false
        trendField.isBezeled = false
        trendField.drawsBackground = false
        let trendColor = insight.trend == "up" ? NSColor.systemGreen : (insight.trend == "down" ? NSColor.systemRed : NSColor.gray)
        trendField.textColor = trendColor
        trendField.frame = NSRect(x: 620, y: 15, width: 50, height: 16)
        container.addSubview(trendField)

        return container
    }

    private func updateCharts() {
        Task {
            do {
                let approvalTrend = try await analyticsEngine.getTrendData(metric: "approval_rate", days: 7)
                let confidenceTrend = try await analyticsEngine.getTrendData(metric: "avg_confidence", days: 7)

                DispatchQueue.main.async {
                    self.drawChart(in: self.approvalRateChartView, data: approvalTrend)
                    self.drawChart(in: self.confidenceTrendChartView, data: confidenceTrend)
                }
            } catch {
                print("Error updating charts: \(error)")
            }
        }
    }

    private func drawChart(in container: NSView, data: [TrendPoint]) {
        // Clear previous
        container.subviews.forEach { $0.removeFromSuperview() }

        guard !data.isEmpty else { return }

        let maxValue = data.map { $0.value }.max() ?? 1.0
        let minValue = data.map { $0.value }.min() ?? 0.0
        let range = max(maxValue - minValue, 0.1)

        let padding: CGFloat = 10
        let chartWidth = container.bounds.width - padding * 2
        let chartHeight = container.bounds.height - padding * 2
        let pointSpacing = chartWidth / CGFloat(max(data.count - 1, 1))

        // Draw grid lines
        for i in 0...5 {
            let yPosition = padding + (chartHeight / 5.0) * CGFloat(i)
            let line = NSView()
            line.wantsLayer = true
            line.layer?.backgroundColor = NSColor.lightGray.withAlphaComponent(0.2).cgColor
            line.frame = NSRect(x: padding, y: yPosition, width: chartWidth, height: 1)
            container.addSubview(line)
        }

        // Draw data points and line
        var previousPoint: NSPoint?

        for (index, point) in data.enumerated() {
            let normalizedValue = (point.value - minValue) / range
            let x = padding + CGFloat(index) * pointSpacing
            let y = padding + normalizedValue * chartHeight

            // Draw point
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3
            dot.layer?.backgroundColor = NSColor.systemBlue.cgColor
            dot.frame = NSRect(x: x - 3, y: y - 3, width: 6, height: 6)
            container.addSubview(dot)

            // Draw line to previous point
            if let prev = previousPoint {
                let line = CAShapeLayer()
                let path = NSBezierPath()
                path.move(to: prev)
                path.line(to: NSPoint(x: x, y: y))
                line.path = path.cgPath
                line.strokeColor = NSColor.systemBlue.cgColor
                line.fillColor = NSColor.clear.cgColor
                line.lineWidth = 2
                container.layer?.addSublayer(line)
            }

            previousPoint = NSPoint(x: x, y: y)
        }
    }

    private func updateStatusIndicator() {
        // Green if processing well, yellow if degraded, red if errors
        if let snapshot = metricsSnapshot {
            let color = snapshot.approvalRate > 0.7 ? NSColor.systemGreen :
                       snapshot.approvalRate > 0.5 ? NSColor.systemYellow :
                       NSColor.systemRed
            statusIndicator.layer?.backgroundColor = color.cgColor
        }
    }
}

#endif
