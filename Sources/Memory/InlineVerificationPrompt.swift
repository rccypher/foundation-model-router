//
//  InlineVerificationPrompt.swift
//  Foundation Model Router
//
//  Actor that checks for pending verifications and formats inline prompts for chat interface.
//  Part of VerificationBrowser parallel implementation.
//

import Foundation

/// Manages inline verification prompts for chat interface
@globalActor
public actor InlineVerificationPrompt {
    public static let shared = InlineVerificationPrompt()

    private let verificationManager = VerificationManager.shared
    private var lastCheckTime: Date?
    private let checkIntervalSeconds: TimeInterval = 300  // 5 minutes

    private init() {}

    // MARK: - Check Logic

    /// Whether to show verification prompt (respects interval)
    public func shouldShowPrompt() async throws -> Bool {
        // Rate limit: only check every 5 minutes
        if let lastCheck = lastCheckTime {
            let elapsed = Date().timeIntervalSince(lastCheck)
            if elapsed < checkIntervalSeconds {
                return false
            }
        }

        let count = try await verificationManager.getVerificationCount()
        lastCheckTime = Date()

        return count > 0
    }

    /// Get banner message for display
    public func getBannerMessage() async throws -> String? {
        let count = try await verificationManager.getVerificationCount()
        guard count > 0 else { return nil }

        let pluralized = count == 1 ? "relationship" : "relationships"
        return "\(count) \(pluralized) need verification"
    }

    // MARK: - Quick Actions

    /// Get top verification items for quick review
    public func getQuickVerificationItems(limit: Int = 3) async throws -> [VerificationItem] {
        return try await verificationManager.getPendingVerifications(limit: limit)
    }

    /// Quick approve a relationship
    public func quickApprove(relationshipId: String) async throws {
        try await verificationManager.approveRelationship(
            id: relationshipId,
            note: "Quick approved from chat"
        )
    }

    /// Quick reject a relationship
    public func quickReject(relationshipId: String) async throws {
        try await verificationManager.rejectRelationship(
            id: relationshipId,
            note: "Quick rejected from chat"
        )
    }

    // MARK: - Banner Generation

    /// Generate banner with quick actions
    public func generateBanner() async throws -> VerificationBanner? {
        let count = try await verificationManager.getVerificationCount()
        guard count > 0 else { return nil }

        let items = try await getQuickVerificationItems(limit: 3)
        let urgency = urgencyLevel(for: count)
        let message = try await getBannerMessage() ?? "Verifications pending"

        let quickActions = items.map { item in
            VerificationBanner.QuickAction(
                relationshipId: item.relationshipId,
                displayText: formatQuickAction(item),
                confidence: item.confidence
            )
        }

        return VerificationBanner(
            message: message,
            count: count,
            urgencyLevel: urgency,
            quickActions: quickActions
        )
    }

    // MARK: - Private Helpers

    private func urgencyLevel(for count: Int) -> VerificationBanner.UrgencyLevel {
        if count >= 50 { return .high }
        if count >= 10 { return .medium }
        return .low
    }

    private func formatQuickAction(_ item: VerificationItem) -> String {
        let from = item.sourceEntityName ?? "Unknown"
        let to = item.targetEntityName ?? "Unknown"
        let type = item.relationshipType.rawValue.replacingOccurrences(of: "_", with: " ")
        return "\(from) \(type) \(to)?"
    }
}
