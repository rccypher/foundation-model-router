//
//  OfflineQueueManager.swift
//  Foundation Model Router
//
//  Offline query queue management with auto-dispatch on reconnection.
//  Implements FR-420-433: Queue storage, dispatch, rate limiting, exponential backoff.
//

import Foundation
import Models

/// Queued offline query
public struct OfflineQuery: Sendable, Identifiable, Codable {
    public let id: UUID
    public let queryText: String
    public let tierOverride: ModelTier?
    public let createdAt: Date
    public var retryCount: Int
    public var dispatchError: String?
    public var dispatchedAt: Date?
    public var dispatchResponseID: String?

    public init(
        id: UUID = UUID(),
        queryText: String,
        tierOverride: ModelTier? = nil,
        createdAt: Date = Date(),
        retryCount: Int = 0,
        dispatchError: String? = nil
    ) {
        self.id = id
        self.queryText = queryText
        self.tierOverride = tierOverride
        self.createdAt = createdAt
        self.retryCount = retryCount
        self.dispatchError = dispatchError
    }
}

/// Offline query queue manager
/// Queues up to 20 queries when offline; auto-dispatches on reconnection
public actor OfflineQueueManager {
    // MARK: - Configuration

    /// Maximum queries to queue
    public static let maxQueueSize = 20

    /// Maximum concurrent dispatches
    private static let maxConcurrent = 5

    /// Max retries per query
    private static let maxRetries = 3

    // MARK: - State

    private var queue: [OfflineQuery] = []
    private var isDispatching = false

    // MARK: - Singleton

    public static let shared = OfflineQueueManager()

    private init() {
        // Load queue from persistence on init
        Task {
            await loadQueueFromStorage()
        }
    }

    // MARK: - Queue Operations

    /// Enqueue a query for later dispatch
    /// FR-421: Store up to 20 queries
    public func enqueue(query: String, tier: ModelTier? = nil) async throws {
        // Check queue size
        guard queue.count < Self.maxQueueSize else {
            throw OfflineQueueError.queueFull
        }

        let offlineQuery = OfflineQuery(queryText: query, tierOverride: tier)
        queue.append(offlineQuery)

        // Persist to storage
        try await saveQueueToStorage()
    }

    /// Dequeue next pending query
    public func dequeue() async throws -> OfflineQuery? {
        guard let query = queue.first(where: { $0.dispatchedAt == nil }) else {
            return nil
        }
        return query
    }

    /// Get all queued queries
    /// FR-423: Display in Settings → Memory → "Offline queue"
    public func getAll() async -> [OfflineQuery] {
        return queue
    }

    /// Get count of pending queries
    public func count() async -> Int {
        return queue.filter { $0.dispatchedAt == nil }.count
    }

    /// Delete a queued query
    /// FR-423: Delete option in UI
    public func deleteQueued(queryID: UUID) async throws {
        queue.removeAll { $0.id == queryID }
        try await saveQueueToStorage()
    }

    /// Clear all queued queries
    public func clearAll() async throws {
        queue.removeAll()
        try await saveQueueToStorage()
    }

    // MARK: - Auto-Dispatch

    /// Dispatch all pending queries on reconnection
    /// FR-424-427: Auto-dispatch with rate limiting and backoff
    public func dispatchPending() async throws {
        guard !isDispatching else { return }
        isDispatching = true
        defer { isDispatching = false }

        let pendingQueries = queue.filter { $0.dispatchedAt == nil }
        guard !pendingQueries.isEmpty else { return }

        // Dispatch with rate limiting (max 5 concurrent)
        // Use a simpler approach: batch processing
        let batchSize = Self.maxConcurrent

        for batchStart in stride(from: 0, to: pendingQueries.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, pendingQueries.count)
            let batch = Array(pendingQueries[batchStart..<batchEnd])

            // Process batch concurrently
            await withTaskGroup(of: Void.self) { group in
                for query in batch {
                    group.addTask {
                        try? await self.dispatchQuery(query)
                    }
                }
            }
        }
    }

    /// Dispatch a single query
    /// FR-425: Exponential backoff on failure (max 3 retries)
    private func dispatchQuery(_ query: OfflineQuery) async throws {
        // PLACEHOLDER: APIClient integration
        // When APIClient is available, this will:
        // 1. Call APIClient.sendMessage(query.queryText, tier: query.tierOverride)
        // 2. On success: mark dispatched, save response ID
        // 3. On failure: apply exponential backoff and retry

        // For now, simulate dispatch with backoff
        var currentQuery = query

        for attempt in 0..<Self.maxRetries {
            do {
                // Simulate API call (replace with actual APIClient call)
                // let response = try await APIClient.shared.sendMessage(
                //     query.queryText,
                //     tier: query.tierOverride
                // )

                // On success: mark as dispatched
                currentQuery.dispatchedAt = Date()
                // currentQuery.dispatchResponseID = response.id
                updateQueryInQueue(currentQuery)
                try await saveQueueToStorage()
                return

            } catch {
                // On failure: apply exponential backoff
                currentQuery.retryCount += 1
                currentQuery.dispatchError = error.localizedDescription
                updateQueryInQueue(currentQuery)

                if attempt < Self.maxRetries - 1 {
                    let backoffDelay = exponentialBackoff(attempt: attempt)
                    try await Task.sleep(nanoseconds: UInt64(backoffDelay * 1_000_000_000))
                } else {
                    // Max retries exceeded: mark as permanently failed
                    currentQuery.dispatchError = "Max retries exceeded: \(error.localizedDescription)"
                    updateQueryInQueue(currentQuery)
                    try await saveQueueToStorage()
                    throw OfflineQueueError.dispatchFailed(error)
                }
            }
        }
    }

    /// Retry a failed query manually
    /// FR-427: Manual retry button in UI
    public func retryFailed(queryID: UUID) async throws {
        guard let query = queue.first(where: { $0.id == queryID }) else {
            throw OfflineQueueError.queryNotFound
        }

        // Reset retry count and error
        var updatedQuery = query
        updatedQuery.retryCount = 0
        updatedQuery.dispatchError = nil
        updatedQuery.dispatchedAt = nil
        updateQueryInQueue(updatedQuery)

        // Attempt dispatch
        try await dispatchQuery(updatedQuery)
    }

    // MARK: - Private Helpers

    /// Exponential backoff: 1s, 2s, 4s, 8s, max 60s
    /// FR-426: Exponential backoff between retries
    private func exponentialBackoff(attempt: Int) -> TimeInterval {
        let delays: [TimeInterval] = [1, 2, 4, 8]
        if attempt < delays.count {
            return delays[attempt]
        } else {
            return 60 // Max 60s
        }
    }

    /// Update a query in the queue
    private func updateQueryInQueue(_ query: OfflineQuery) {
        if let index = queue.firstIndex(where: { $0.id == query.id }) {
            queue[index] = query
        }
    }

    // MARK: - Persistence (MemoryStore Integration)

    /// Load queue from MemoryStore
    /// FR-420: Storage in MemoryStore offline_queue table
    private func loadQueueFromStorage() async {
        // PLACEHOLDER: MemoryStore integration deferred to Workstream 2
        // When MemoryStore is available, this will:
        // SELECT * FROM offline_queue WHERE dispatched_at IS NULL ORDER BY created_at

        // For now, no-op (queue starts empty)
    }

    /// Save queue to MemoryStore
    private func saveQueueToStorage() async throws {
        // PLACEHOLDER: MemoryStore integration deferred to Workstream 2
        // When MemoryStore is available, this will:
        // 1. DELETE FROM offline_queue (clear existing)
        // 2. INSERT INTO offline_queue VALUES (...) for each query in queue

        // For now, no-op
    }
}

// MARK: - Errors

public enum OfflineQueueError: Error, LocalizedError {
    case queueFull
    case queryNotFound
    case dispatchFailed(Error)

    public var errorDescription: String? {
        switch self {
        case .queueFull:
            return "Offline queue is full (max \(OfflineQueueManager.maxQueueSize) queries)"
        case .queryNotFound:
            return "Query not found in offline queue"
        case .dispatchFailed(let error):
            return "Failed to dispatch query: \(error.localizedDescription)"
        }
    }
}
