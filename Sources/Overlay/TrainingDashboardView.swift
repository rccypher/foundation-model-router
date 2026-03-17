//
//  TrainingDashboardView.swift
//  Foundation Model Router
//
//  ML Training Dashboard for metrics, recommendations, and advanced analytics.
//  Part of Milestone C: ML Training Integration.
//

import Foundation
import SwiftUI

/// Comprehensive ML training dashboard with metrics, recommendations, and insights
public struct TrainingDashboardView: View {
    @State private var trainingMetrics: TrainingMetrics?
    @State private var rollingWindowMetrics: RollingWindowMetrics?
    @State private var recommendations: [Recommendation] = []
    @State private var actionPlan: ActionPlan?
    @State private var anomalyReport: AnomalyReport?
    @State private var performanceInsight: PerformanceInsight?
    @State private var isLoading = true
    @State private var selectedTab: DashboardTab = .overview
    @State private var errorMessage: String?
    @State private var autoRefreshEnabled = true

    enum DashboardTab: String, CaseIterable {
        case overview = "Overview"
        case metrics = "Metrics"
        case recommendations = "Recommendations"
        case anomalies = "Anomalies"
        case export = "Export"

        var icon: String {
            switch self {
            case .overview: return "chart.bar"
            case .metrics: return "chart.line"
            case .recommendations: return "lightbulb"
            case .anomalies: return "exclamationmark.triangle"
            case .export: return "tray.and.arrow.down"
            }
        }
    }

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView

            Divider()

            // Tab selector
            tabSelector

            Divider()

            // Content
            if isLoading {
                loadingView
            } else if let error = errorMessage {
                errorView(error)
            } else {
                tabContent
            }
        }
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .onAppear {
            loadDashboardData()
            if autoRefreshEnabled {
                setupAutoRefresh()
            }
        }
    }

    // MARK: - Header View

    private var headerView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ML Training Dashboard")
                    .font(.system(size: 14, weight: .semibold))
                Text("Real-time metrics and recommendations")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Refresh button
            Button(action: loadDashboardData) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(PlainButtonStyle())
            .padding(6)
        }
        .padding(12)
    }

    // MARK: - Tab Selector

    private var tabSelector: some View {
        HStack(spacing: 0) {
            ForEach(DashboardTab.allCases, id: \.self) { tab in
                Button(action: { selectedTab = tab }) {
                    HStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(selectedTab == tab ? .white : .secondary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                .buttonStyle(PlainButtonStyle())
                .background(selectedTab == tab ? Color.accentColor : Color.clear)

                if tab != DashboardTab.allCases.last {
                    Divider()
                }
            }
            Spacer()
        }
    }

    // MARK: - Tab Content

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .overview:
            overviewTabContent
        case .metrics:
            metricsTabContent
        case .recommendations:
            recommendationsTabContent
        case .anomalies:
            anomaliesTabContent
        case .export:
            exportTabContent
        }
    }

    // MARK: - Overview Tab

    private var overviewTabContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Key metrics cards
                if let metrics = trainingMetrics {
                    VStack(spacing: 12) {
                        metricsCard("Total Feedback", "\(metrics.totalFeedback)", .blue)
                        metricsCard("Approval Rate", String(format: "%.1f%%", metrics.approvalRate * 100), .green)
                        metricsCard("Confidence Improvement", String(format: "%.2f", metrics.confidenceImprovement), .purple)
                        metricsCard("Avg New Confidence", String(format: "%.2f", metrics.avgNewConfidence), .orange)
                    }
                    .padding(12)
                }

                Divider()
                    .padding(.vertical, 8)

                // Performance trend
                if let insight = performanceInsight {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "arrow.trend.up")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Performance Trend")
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Text(insight.trend.rawValue.capitalized)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(trendColor(insight.trend))
                        }

                        Text(insight.recommendation)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                    }
                    .padding(12)
                    .background(Color(.controlBackgroundColor))
                    .cornerRadius(6)
                    .padding(12)
                }

                Spacer()
            }
        }
    }

    // MARK: - Metrics Tab

    private var metricsTabContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let metrics = trainingMetrics {
                    // 7-day metrics
                    metricsSection(title: "7-Day Metrics", metrics: metrics)
                }

                if let rolling = rollingWindowMetrics {
                    Divider()
                        .padding(.vertical, 8)

                    // 30-day metrics
                    metricsSection(title: "30-Day Metrics", metrics: rolling.window30Day)

                    Divider()
                        .padding(.vertical, 8)

                    // 90-day metrics
                    metricsSection(title: "90-Day Metrics", metrics: rolling.window90Day)
                }

                Spacer()
            }
            .padding(12)
        }
    }

    // MARK: - Recommendations Tab

    private var recommendationsTabContent: some View {
        ScrollView {
            VStack(spacing: 12) {
                if recommendations.isEmpty {
                    emptyRecommendationsView
                } else {
                    ForEach(recommendations, id: \.id) { rec in
                        recommendationCard(rec)
                    }
                }

                Spacer()
            }
            .padding(12)
        }
    }

    // MARK: - Anomalies Tab

    private var anomaliesTabContent: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let report = anomalyReport {
                    if report.anomalies.isEmpty {
                        Text("No anomalies detected")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .padding(20)
                    } else {
                        ForEach(report.anomalies, id: \.timestamp) { anomaly in
                            anomalyCard(anomaly)
                        }
                    }
                }

                Spacer()
            }
            .padding(12)
        }
    }

    // MARK: - Export Tab

    private var exportTabContent: some View {
        VStack(spacing: 16) {
            Text("Export Training Data")
                .font(.system(size: 13, weight: .semibold))

            VStack(spacing: 8) {
                exportButton("Export Metrics (CSV)", action: {
                    Task {
                        try? await exportMetrics()
                    }
                })

                exportButton("Export Feedback (CSV)", action: {
                    Task {
                        try? await exportFeedback()
                    }
                })

                exportButton("Export Full Report (JSON)", action: {
                    Task {
                        try? await exportFullReport()
                    }
                })
            }

            Spacer()

            Text("Select a time period:")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            VStack(spacing: 4) {
                exportButton("Last 7 Days", action: {})
                exportButton("Last 30 Days", action: {})
                exportButton("Last 90 Days", action: {})
            }

            Spacer()
        }
        .padding(12)
    }

    // MARK: - Card Views

    private func metricsCard(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(color)
            }

            Spacer()

            Circle()
                .fill(color.opacity(0.2))
                .frame(width: 40, height: 40)
                .overlay(
                    Circle()
                        .stroke(color, lineWidth: 2)
                )
        }
        .padding(12)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
    }

    private func metricsSection(title: String, metrics: TrainingMetrics) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)

            VStack(spacing: 8) {
                metricRow("Total Feedback", "\(metrics.totalFeedback)")
                metricRow("Approvals", "\(metrics.approveCount)")
                metricRow("Rejections", "\(metrics.rejectCount)")
                metricRow("Corrections", "\(metrics.correctCount)")
                metricRow("Approval Rate", String(format: "%.1f%%", metrics.approvalRate * 100))
                metricRow("Confidence Change", String(format: "%+.3f", metrics.confidenceImprovement))
            }
            .padding(10)
            .background(Color(.controlBackgroundColor))
            .cornerRadius(6)

            if !metrics.methodMetrics.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("By Extraction Method")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)

                    ForEach(metrics.methodMetrics, id: \.method) { method in
                        metricRow(
                            method.method,
                            "\(method.totalCount) items • \(String(format: "%.0f%%", method.approvalRate * 100))"
                        )
                    }
                }
                .padding(10)
                .background(Color(.windowBackgroundColor))
                .cornerRadius(6)
            }
        }
    }

    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.primary)
        }
    }

    private func recommendationCard(_ rec: Recommendation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11))
                    .foregroundColor(priorityColor(rec.priority))

                Text(rec.title)
                    .font(.system(size: 12, weight: .semibold))

                Spacer()

                Text(rec.priority.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(priorityColor(rec.priority))
                    .cornerRadius(3)
            }

            Text(rec.description)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .lineLimit(2)
        }
        .padding(10)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
    }

    private func anomalyCard(_ anomaly: Anomaly) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(severityColor(anomaly.severity))

                Text(anomaly.type.rawValue.replacingOccurrences(of: "_", with: " "))
                    .font(.system(size: 11, weight: .semibold))

                Spacer()

                Text(anomaly.severity.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(severityColor(anomaly.severity))
                    .cornerRadius(3)
            }

            Text(anomaly.description)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .padding(10)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
    }

    private func exportButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 11))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                Spacer()
            }
            .foregroundColor(.white)
            .padding(10)
            .background(Color.accentColor)
            .cornerRadius(4)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - Empty States

    private var emptyRecommendationsView: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 32))
                .foregroundColor(.green)

            Text("All systems optimal")
                .font(.system(size: 12, weight: .semibold))

            Text("No recommendations at this time")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(20)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("Loading dashboard...")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .frame(maxHeight: .infinity)
        .padding(40)
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 32))
                .foregroundColor(.red)

            Text("Error loading dashboard")
                .font(.system(size: 12, weight: .semibold))

            Text(error)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineLimit(3)
        }
        .padding(20)
    }

    // MARK: - Helpers

    private func priorityColor(_ priority: Recommendation.Priority) -> Color {
        switch priority {
        case .high: return .red
        case .medium: return .orange
        case .low: return .yellow
        }
    }

    private func trendColor(_ trend: PerformanceInsight.Trend) -> Color {
        switch trend {
        case .improving: return .green
        case .stable: return .blue
        case .declining: return .red
        }
    }

    private func severityColor(_ severity: Anomaly.Severity) -> Color {
        switch severity {
        case .high: return .red
        case .medium: return .orange
        case .low: return .yellow
        }
    }

    private func setupAutoRefresh() {
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            loadDashboardData()
        }
    }

    private func loadDashboardData() {
        Task {
            do {
                isLoading = true

                async let metrics = MLTrainingPipeline.shared.calculateTrainingMetrics(days: 7)
                async let rolling = MLTrainingPipeline.shared.calculateRollingWindowMetrics()
                async let recs = RecommendationEngine.shared.generateRecommendations(limit: 10)
                async let anomalies = MLTrainingPipeline.shared.detectAnomalies(days: 7)
                async let insight = RecommendationEngine.shared.generatePerformanceInsight()

                await MainActor.run {
                    self.trainingMetrics = try? await metrics
                    self.rollingWindowMetrics = try? await rolling
                    self.recommendations = (try? await recs) ?? []
                    self.anomalyReport = try? await anomalies
                    self.performanceInsight = try? await insight
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }

    private func exportMetrics() async throws {
        let csv = try await MLTrainingPipeline.shared.exportMetricsToCSV(days: 7)
        try saveToPasteboard(csv)
    }

    private func exportFeedback() async throws {
        let csv = try await MLTrainingPipeline.shared.exportFeedbackToCSV(days: 7)
        try saveToPasteboard(csv)
    }

    private func exportFullReport() async throws {
        // Placeholder for full report export
        try saveToPasteboard("Full report export - not yet implemented")
    }

    private func saveToPasteboard(_ content: String) throws {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        #endif
    }
}

// MARK: - Preview

#if DEBUG
struct TrainingDashboardView_Previews: PreviewProvider {
    static var previews: some View {
        TrainingDashboardView()
            .frame(width: 700, height: 800)
    }
}
#endif
