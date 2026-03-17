//
//  VerificationBannerView.swift
//  Foundation Model Router
//
//  Inline banner view for displaying pending relationship verifications.
//  Integrates with ChatOverlayView.
//

import Foundation
import SwiftUI
import Models
@_exported import Memory

/// Inline banner showing pending verification count with quick actions
public struct VerificationBannerView: View {
    let banner: VerificationBanner
    let onReviewTapped: () -> Void
    let onQuickApprove: (String) -> Void
    let onQuickReject: (String) -> Void
    let onDismiss: () -> Void

    @State private var showingQuickActions = false

    public init(
        banner: VerificationBanner,
        onReviewTapped: @escaping () -> Void,
        onQuickApprove: @escaping (String) -> Void,
        onQuickReject: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.banner = banner
        self.onReviewTapped = onReviewTapped
        self.onQuickApprove = onQuickApprove
        self.onQuickReject = onQuickReject
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 12) {
            // Header with message and urgency indicator
            HStack {
                // Urgency indicator
                Circle()
                    .fill(urgencyColor)
                    .frame(width: 8, height: 8)

                Text(banner.message)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                // Close button
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(PlainButtonStyle())
            }

            // Quick action buttons
            if !banner.quickActions.isEmpty {
                VStack(spacing: 8) {
                    ForEach(banner.quickActions, id: \.relationshipId) { action in
                        quickActionRow(action)
                    }
                }
                .padding(8)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(6)

                // View full browser link
                Button(action: onReviewTapped) {
                    HStack {
                        Text("Review all verifications")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.accentColor)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11))
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(12)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(borderColor, lineWidth: 1)
        )
    }

    // MARK: - Quick Action Row

    private func quickActionRow(_ action: VerificationBanner.QuickAction) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(action.displayText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                confidenceBadge(action.confidence)
            }

            Spacer()

            HStack(spacing: 8) {
                Button(action: { onQuickReject(action.relationshipId) }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Color.red)
                        .cornerRadius(4)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { onQuickApprove(action.relationshipId) }) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Color.green)
                        .cornerRadius(4)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(8)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(4)
    }

    // MARK: - Confidence Badge

    private func confidenceBadge(_ confidence: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "percent")
                .font(.system(size: 10))

            Text(String(format: "%.0f%%", confidence * 100))
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundColor(.secondary)
        .padding(4)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(3)
    }

    // MARK: - Styling

    private var urgencyColor: Color {
        switch banner.urgencyLevel {
        case .low:
            return Color.blue
        case .medium:
            return Color.orange
        case .high:
            return Color.red
        }
    }

    private var borderColor: Color {
        switch banner.urgencyLevel {
        case .low:
            return Color.blue.opacity(0.3)
        case .medium:
            return Color.orange.opacity(0.3)
        case .high:
            return Color.red.opacity(0.3)
        }
    }
}

// MARK: - Preview

#if DEBUG
struct VerificationBannerView_Previews: PreviewProvider {
    static var previews: some View {
        let banner = VerificationBanner(
            message: "3 relationships need verification",
            count: 3,
            urgencyLevel: .medium,
            quickActions: [
                VerificationBanner.QuickAction(
                    relationshipId: "rel1",
                    displayText: "Alice manages ProjectX?",
                    confidence: 0.85
                ),
                VerificationBanner.QuickAction(
                    relationshipId: "rel2",
                    displayText: "ProjectX depends on Budget?",
                    confidence: 0.72
                )
            ]
        )

        VerificationBannerView(
            banner: banner,
            onReviewTapped: {},
            onQuickApprove: { _ in },
            onQuickReject: { _ in },
            onDismiss: {}
        )
        .padding(16)
        .frame(maxWidth: 500)
    }
}
#endif
