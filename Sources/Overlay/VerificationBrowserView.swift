//
//  VerificationBrowserView.swift
//  Foundation Model Router
//
//  Comprehensive verification browser with filtering, statistics, and bulk operations.
//

import Foundation
import SwiftUI
import Models
import Models
@_exported import Memory
/// Main verification browser view with filters and statistics
public struct VerificationBrowserView: View {
    private let browser = VerificationBrowser.shared
    @State private var items: [VerificationItem] = []
    @State private var stats: VerificationStats?
    @State private var isLoading = true
    @State private var selectedFilter: FilterOption = .all
    @State private var errorMessage: String?

    enum FilterOption: String, CaseIterable {
        case all = "All"
        case highConfidence = "High (>85%)"
        case mediumConfidence = "Medium (60-85%)"
        case lowConfidence = "Low (<60%)"

        var label: String { self.rawValue }
    }

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView

            Divider()

            if isLoading {
                VStack {
                    ProgressView()
                        .controlSize(.large)
                    Text("Loading verifications...")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
                .padding(40)
            } else if items.isEmpty {
                emptyStateView
            } else {
                VStack(spacing: 16) {
                    // Statistics
                    if let stats = stats {
                        statisticsView(stats)
                    }

                    // Filter selector
                    filterSelectorView

                    // Item list
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(items, id: \.id) { item in
                                verificationItemView(item)
                            }
                        }
                        .padding(12)
                    }

                    // Bulk action buttons
                    bulkActionsView
                }
                .padding(12)
            }

            if let errorMessage = errorMessage {
                Divider()
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
                    .padding(8)
            }
        }
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .onAppear {
            loadVerifications()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Relationship Verification")
                    .font(.system(size: 13, weight: .semibold))
                Text("\(items.count) pending")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .padding(12)
    }

    // MARK: - Statistics View

    private func statisticsView(_ stats: VerificationStats) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                statBox(
                    label: "Pending",
                    value: "\(stats.totalPending)",
                    color: .orange
                )

                statBox(
                    label: "Verified",
                    value: "\(stats.totalVerified)",
                    color: .green
                )

                statBox(
                    label: "Approval Rate",
                    value: String(format: "%.0f%%", stats.approvalRate * 100),
                    color: .blue
                )
            }
        }
        .padding(12)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
    }

    private func statBox(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(color)

            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
    }

    // MARK: - Filter Selector

    private var filterSelectorView: some View {
        VStack(spacing: 8) {
            Text("Filter by Confidence")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)

            HStack(spacing: 6) {
                ForEach(FilterOption.allCases, id: \.self) { option in
                    Button(action: { selectedFilter = option }) {
                        Text(option.label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(selectedFilter == option ? .white : .primary)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .background(selectedFilter == option ? Color.accentColor : Color(.controlBackgroundColor))
                            .cornerRadius(4)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                Spacer()
            }
        }
    }

    // MARK: - Verification Item View

    private func verificationItemView(_ item: VerificationItem) -> some View {
        VStack(spacing: 8) {
            // Relationship display
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(item.sourceEntityName ?? "Unknown") → \(item.targetEntityName ?? "Unknown")")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)

                    HStack(spacing: 8) {
                        Text(item.relationshipType.rawValue.replacingOccurrences(of: "_", with: " "))
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)

                        confidenceBadge(item.confidence, level: item.confidenceLevel)
                    }
                }

                Spacer()

                // Confidence percentage
                Text(String(format: "%.0f%%", item.confidence * 100))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(confidenceColor(item.confidence))
            }

            Divider()

            // Action buttons
            HStack(spacing: 8) {
                Button(action: { rejectItem(item) }) {
                    Label("Reject", systemImage: "xmark.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.red)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(6)
                .background(Color.red.opacity(0.1))
                .cornerRadius(4)

                Spacer()

                Button(action: { approveItem(item) }) {
                    Label("Approve", systemImage: "checkmark.circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.green)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(6)
                .background(Color.green.opacity(0.1))
                .cornerRadius(4)
            }
        }
        .padding(10)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color(.separatorColor), lineWidth: 1)
        )
    }

    // MARK: - Bulk Actions

    private var bulkActionsView: some View {
        HStack(spacing: 8) {
            Button(action: bulkRejectLowConfidence) {
                Label("Reject Low", systemImage: "xmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
            }
            .buttonStyle(PlainButtonStyle())
            .padding(8)
            .background(Color.red)
            .cornerRadius(4)

            Spacer()

            Button(action: bulkApproveHighConfidence) {
                Label("Approve High", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
            }
            .buttonStyle(PlainButtonStyle())
            .padding(8)
            .background(Color.green)
            .cornerRadius(4)
        }
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundColor(.green)

            Text("All relationships verified!")
                .font(.system(size: 14, weight: .semibold))

            Text("No pending verifications at this time.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
        .frame(maxHeight: .infinity)
        .padding(40)
    }

    // MARK: - Helpers

    private func confidenceBadge(_ confidence: Double, level: ConfidenceLevel) -> some View {
        HStack(spacing: 2) {
            Circle()
                .fill(confidenceColor(confidence))
                .frame(width: 4, height: 4)

            Text(level.rawValue)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundColor(confidenceColor(confidence))
        .padding(4)
        .background(confidenceColor(confidence).opacity(0.1))
        .cornerRadius(3)
    }

    private func confidenceColor(_ confidence: Double) -> Color {
        if confidence >= 0.80 { return .green }
        if confidence >= 0.60 { return .orange }
        return .red
    }

    // MARK: - Actions

    private func loadVerifications() {
        Task {
            do {
                isLoading = true
                let loadedItems = try await browser.getVerificationQueue(filter: VerificationBrowser.QueueFilter.all)
                let loadedStats = try await browser.getVerificationStats()

                await MainActor.run {
                    items = filterItems(loadedItems)
                    stats = loadedStats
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

    private func filterItems(_ allItems: [VerificationItem]) -> [VerificationItem] {
        switch selectedFilter {
        case .all:
            return allItems
        case .highConfidence:
            return allItems.filter { $0.confidence >= 0.85 }
        case .mediumConfidence:
            return allItems.filter { $0.confidence >= 0.60 && $0.confidence < 0.85 }
        case .lowConfidence:
            return allItems.filter { $0.confidence < 0.60 }
        }
    }

    private func approveItem(_ item: VerificationItem) {
        Task {
            do {
                try await VerificationManager.shared.approveRelationship(id: item.relationshipId)
                await MainActor.run {
                    items.removeAll { $0.id == item.id }
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to approve: \(error.localizedDescription)"
                }
            }
        }
    }

    private func rejectItem(_ item: VerificationItem) {
        Task {
            do {
                try await VerificationManager.shared.rejectRelationship(id: item.relationshipId)
                await MainActor.run {
                    items.removeAll { $0.id == item.id }
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to reject: \(error.localizedDescription)"
                }
            }
        }
    }

    private func bulkApproveHighConfidence() {
        Task {
            do {
                let approved = try await browser.bulkApprove(filter: VerificationBrowser.QueueFilter.highConfidence(threshold: 0.85))
                await MainActor.run {
                    items.removeAll { $0.confidence >= 0.85 }
                    errorMessage = "Approved \(approved) relationships"
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Bulk approve failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func bulkRejectLowConfidence() {
        Task {
            do {
                let rejected = try await browser.bulkReject(filter: VerificationBrowser.QueueFilter.lowConfidence(threshold: 0.60))
                await MainActor.run {
                    items.removeAll { $0.confidence < 0.60 }
                    errorMessage = "Rejected \(rejected) relationships"
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Bulk reject failed: \(error.localizedDescription)"
                }
            }
        }
    }
}

// MARK: - Preview

#if DEBUG
struct VerificationBrowserView_Previews: PreviewProvider {
    static var previews: some View {
        VerificationBrowserView()
            .frame(width: 500, height: 600)
    }
}
#endif
