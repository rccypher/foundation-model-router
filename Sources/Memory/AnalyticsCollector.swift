//
//  AnalyticsCollector.swift
//  Foundation Model Router
//
//  Collects analytics events from verification workflows.
//  Part of Milestone E: Analytics Dashboard.
//

import Foundation

/// Collects verification and user behavior analytics
@globalActor
public actor AnalyticsCollector {
    public static let shared = AnalyticsCollector()

    private weak var memoryStore: MemoryStore?
    private var eventBuffer: [AnalyticsEvent] = []
    private let bufferFlushThreshold: Int = 25 // Optimized: flush at 25 instead of 50
    private let bufferFlushInterval: TimeInterval = 5.0 // Optimized: 5 seconds instead of 10
    private var lastFlushTime: Date = Date()
    private var flushTimer: Task<Void, Never>?

    private init() {
        // Auto-flush timer will be started on initialization
    }

    // MARK: - Initialization

    /// Initialize with memory store reference
    public func initialize(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    // MARK: - Event Collection

    /// Record a verification action
    public func collectVerificationEvent(
        action: String, // "approve", "reject"
        relationshipId: String,
        metadata: [String: AnyCodable]? = nil
    ) {
        let event = AnalyticsEvent(
            eventType: "verification",
            relationshipId: relationshipId,
            action: action,
            metadata: metadata
        )
        eventBuffer.append(event)

        // Flush if buffer reaches optimized threshold
        if eventBuffer.count >= bufferFlushThreshold {
            Task {
                await flushEvents()
            }
        }
    }

    /// Track user behavior and time spent
    public func collectUserBehavior(
        action: String, // "view", "verify", "adjust"
        duration: TimeInterval, // seconds
        metadata: [String: AnyCodable]? = nil
    ) {
        var meta = metadata ?? [:]
        meta["duration"] = .double(duration)

        let event = AnalyticsEvent(
            eventType: "user_behavior",
            action: action,
            metadata: meta
        )
        eventBuffer.append(event)
    }

    /// Track extraction method performance
    public func collectExtractionMethodPerformance(
        method: String, // "ai_inference", "heuristic", etc
        success: Bool,
        confidence: Double,
        metadata: [String: AnyCodable]? = nil
    ) {
        var meta = metadata ?? [:]
        meta["success"] = .bool(success)
        meta["confidence"] = .double(confidence)

        let event = AnalyticsEvent(
            eventType: "performance",
            action: method,
            metadata: meta
        )
        eventBuffer.append(event)
    }

    /// Track relationship type accuracy
    public func collectRelationshipTypeAccuracy(
        type: String,
        approved: Bool,
        confidence: Double,
        metadata: [String: AnyCodable]? = nil
    ) {
        var meta = metadata ?? [:]
        meta["type"] = .string(type)
        meta["approved"] = .bool(approved)
        meta["confidence"] = .double(confidence)

        let event = AnalyticsEvent(
            eventType: "performance",
            action: "relationship_type_accuracy",
            metadata: meta
        )
        eventBuffer.append(event)
    }

    /// Flush all buffered events to database
    public func flushEvents() async {
        guard !eventBuffer.isEmpty else { return }
        guard let store = memoryStore else { return }

        let eventsToFlush = eventBuffer
        eventBuffer = []
        lastFlushTime = Date()

        for event in eventsToFlush {
            try? await store.recordAnalyticsEvent(event)
        }
    }

    /// Get current buffer size
    public func getBufferSize() -> Int {
        return eventBuffer.count
    }

    /// Get last flush time
    public func getLastFlushTime() -> Date {
        return lastFlushTime
    }

    /// Start automatic flush timer
    public func startAutoFlush() {
        stopAutoFlush()
        flushTimer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(bufferFlushInterval * 1_000_000_000))
                if !Task.isCancelled {
                    await flushEvents()
                }
            }
        }
    }

    /// Stop automatic flush timer
    public func stopAutoFlush() {
        flushTimer?.cancel()
        flushTimer = nil
    }

}
