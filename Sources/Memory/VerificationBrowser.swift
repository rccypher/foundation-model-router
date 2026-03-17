//
//  VerificationBrowser.swift
//  Foundation Model Router
//
//  Comprehensive verification browser with filters, bulk operations, and statistics.
//  Part of VerificationBrowser parallel implementation.
//

import Foundation

/// Comprehensive verification browser with filters and bulk operations
@globalActor
public actor VerificationBrowser {
    public static let shared = VerificationBrowser()

    private let verificationManager = VerificationManager.shared
    private weak var memoryStore: MemoryStore?

    private init() {}

    /// Initialize with MemoryStore dependency
    public func initialize(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    // MARK: - Browsing

    /// Get verification queue with filters
    public func getVerificationQueue(filter: QueueFilter = .all) async throws -> [VerificationItem] {
        let items = try await verificationManager.getPendingVerifications(limit: 1000)
        return applyFilter(items, filter: filter)
    }

    /// Get verification history with filters
    public func getVerificationHistory(filter: HistoryFilter = .all) async throws -> [VerificationResult] {
        let history = try await verificationManager.getVerificationHistory(limit: 1000)
        return applyHistoryFilter(history, filter: filter)
    }

    // MARK: - Filters

    /// Filters for browsing verification queue
    public enum QueueFilter: Sendable {
        case all
        case highConfidence(threshold: Double)
        case lowConfidence(threshold: Double)
        case byType(RelationType)
        case byExtractionMethod(String)
    }

    /// Filters for browsing verification history
    public enum HistoryFilter: Sendable {
        case all
        case approved
        case rejected
        case adjusted
        case last24Hours
        case lastWeek
    }

    // MARK: - Bulk Operations

    /// Bulk approve by filter
    public func bulkApprove(filter: QueueFilter) async throws -> Int {
        let items = try await getVerificationQueue(filter: filter)

        for item in items {
            try await verificationManager.approveRelationship(
                id: item.relationshipId,
                note: "Bulk approved"
            )
        }

        return items.count
    }

    /// Bulk reject by filter
    public func bulkReject(filter: QueueFilter) async throws -> Int {
        let items = try await getVerificationQueue(filter: filter)

        for item in items {
            try await verificationManager.rejectRelationship(
                id: item.relationshipId,
                note: "Bulk rejected"
            )
        }

        return items.count
    }

    // MARK: - Statistics

    /// Get verification statistics
    public func getVerificationStats() async throws -> VerificationStats {
        let history = try await getVerificationHistory()
        let pending = try await verificationManager.getVerificationCount()

        let approved = history.filter { $0.action == .approve }.count
        let rejected = history.filter { $0.action == .reject }.count
        let total = approved + rejected

        let approvalRate = total > 0 ? Double(approved) / Double(total) : 0.0

        return VerificationStats(
            totalPending: pending,
            totalVerified: history.count,
            approvalRate: approvalRate,
            avgConfidenceApproved: 0.0,
            avgConfidenceRejected: 0.0,
            verificationsByType: [:]
        )
    }

    // MARK: - Private Helpers

    private func applyFilter(_ items: [VerificationItem], filter: QueueFilter) -> [VerificationItem] {
        switch filter {
        case .all:
            return items
        case .highConfidence(let threshold):
            return items.filter { $0.confidence >= threshold }
        case .lowConfidence(let threshold):
            return items.filter { $0.confidence < threshold }
        case .byType(let type):
            return items.filter { $0.relationshipType == type }
        case .byExtractionMethod(let method):
            return items.filter { $0.extractionMethod == method }
        }
    }

    private func applyHistoryFilter(_ items: [VerificationResult], filter: HistoryFilter) -> [VerificationResult] {
        switch filter {
        case .all:
            return items
        case .approved:
            return items.filter { $0.action == .approve }
        case .rejected:
            return items.filter { $0.action == .reject }
        case .adjusted:
            return items.filter { $0.action == .adjustConfidence }
        case .last24Hours:
            let cutoff = Int(Date().timeIntervalSince1970) - (24 * 60 * 60)
            return items.filter { $0.timestamp >= cutoff }
        case .lastWeek:
            let cutoff = Int(Date().timeIntervalSince1970) - (7 * 24 * 60 * 60)
            return items.filter { $0.timestamp >= cutoff }
        }
    }
}
