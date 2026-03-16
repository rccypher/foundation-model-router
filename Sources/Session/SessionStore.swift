//
//  SessionStore.swift
//  Foundation Model Router
//
//  Session context management with timeout logic and MemoryStore persistence.
//  Implements FR-400-403: Session lifecycle, timeout, hard caps, clear, persistence.
//

import Foundation
import Models

/// In-memory session context management
/// Handles message history, timeout tracking, capacity checks, and persistence
public actor SessionStore {
    // MARK: - Session State

    public let sessionID: UUID
    public let createdAt: Date
    public private(set) var lastActivityAt: Date

    public private(set) var messages: [Message] = []
    public private(set) var currentTier: ModelTier = .tier2

    // MARK: - Configuration

    /// Timeout duration in minutes (5, 15, 30, 60, or 0 for never)
    public var timeoutMinutes: Int = 30

    // Hard limits (FR-402)
    public static let maxTurns = 500
    public static let maxTokens = 50_000

    // MARK: - Private State

    private var windowHidden: Bool = false
    private var windowHiddenSince: Date?

    // MARK: - Initialization

    public init(
        sessionID: UUID = UUID(),
        createdAt: Date = Date(),
        timeoutMinutes: Int = 30
    ) {
        self.sessionID = sessionID
        self.createdAt = createdAt
        self.lastActivityAt = Date()
        self.timeoutMinutes = timeoutMinutes
    }

    // MARK: - Message Management

    /// Append a message to the session
    public func append(message: Message) async {
        messages.append(message)
        lastActivityAt = Date()
    }

    /// Append a user message
    public func appendUser(content: String) async {
        let message = Message(role: .user, content: content)
        await append(message: message)
    }

    /// Append an assistant message with metadata
    public func appendAssistant(
        content: String,
        model: String? = nil,
        tokenCount: Int? = nil
    ) async {
        let message = Message(role: .assistant, content: content)
        messages.append(message)
        lastActivityAt = Date()

        // Update current tier if model is provided
        if let model = model {
            updateTierFromModel(model)
        }
    }

    /// Get all messages in the session
    public func getMessages() -> [Message] {
        return messages
    }

    /// Get turn count (user messages only)
    public func getTurnCount() -> Int {
        return messages.filter { $0.role == .user }.count
    }

    /// Get estimated total token count
    public func getTokenCount() -> Int {
        // Simple estimation: ~4 chars per token
        let totalChars = messages.reduce(0) { sum, msg in
            sum + msg.content.count
        }
        return totalChars / 4
    }

    // MARK: - Session Lifecycle

    /// Clear the session and persist to MemoryStore
    /// FR-403: Explicit clear via Cmd+K
    public func clear() async throws {
        // Persist current session before clearing
        if !messages.isEmpty {
            try await persistToMemoryStore(endedReason: "user_cleared")
        }

        // Clear state
        messages.removeAll()
        lastActivityAt = Date()
    }

    /// Mark window as hidden (starts timeout timer)
    /// FR-401: Timeout logic based on window visibility
    public func setWindowHidden(_ hidden: Bool) {
        windowHidden = hidden
        if hidden {
            windowHiddenSince = Date()
        } else {
            windowHiddenSince = nil
        }
    }

    /// Check if session should timeout
    /// FR-401: 30 min window-hidden inactivity (configurable)
    /// Returns true if timed out
    public func checkTimeout() -> Bool {
        guard windowHidden else { return false }
        guard timeoutMinutes > 0 else { return false } // Never timeout if set to 0

        guard let hiddenSince = windowHiddenSince else { return false }

        let elapsed = Date().timeIntervalSince(hiddenSince)
        let timeoutSeconds = TimeInterval(timeoutMinutes * 60)

        return elapsed > timeoutSeconds
    }

    /// Check if session has reached capacity limits
    /// FR-402: Hard cap of 500 turns OR 50,000 tokens
    /// Returns (exceeded, reason)
    public func checkCapacity() -> (Bool, String?) {
        let turnCount = getTurnCount()
        let tokenCount = getTokenCount()

        if turnCount >= Self.maxTurns {
            return (true, "Session limit: \(Self.maxTurns) turns reached")
        }

        if tokenCount >= Self.maxTokens {
            return (true, "Session limit: \(Self.maxTokens) tokens reached")
        }

        return (false, nil)
    }

    // MARK: - Tier Management

    /// Update current tier
    public func setCurrentTier(_ tier: ModelTier) {
        currentTier = tier
    }

    /// Get current tier
    public func getCurrentTier() -> ModelTier {
        return currentTier
    }

    // MARK: - Private Helpers

    private func updateTierFromModel(_ model: String) {
        // Infer tier from model name
        let modelLower = model.lowercased()
        if modelLower.contains("opus") {
            currentTier = .tier4
        } else if modelLower.contains("sonnet") {
            currentTier = .tier3
        } else if modelLower.contains("haiku") {
            currentTier = .tier2
        } else if modelLower.contains("foundation") || modelLower.contains("on-device") {
            currentTier = .tier1
        }
    }

    // MARK: - MemoryStore Persistence

    /// Persist session to MemoryStore
    /// FR-403: Save session on timeout/clear/termination
    private func persistToMemoryStore(endedReason: String) async throws {
        // PLACEHOLDER: MemoryStore integration deferred to Workstream 2
        // When MemoryStore is available, this will:
        // 1. INSERT INTO sessions (id, created_at, ended_at, ended_reason, turn_count, summary)
        // 2. INSERT INTO session_turns (session_id, turn_index, role, content, model_used, ...)
        //    FOR EACH message in messages array

        // For now, log persistence (implementation when MemoryStore is ready)
        let summary = generateSessionSummary()

        // TODO: Replace with actual MemoryStore call
        // try await MemoryStore.shared.saveSession(
        //     id: sessionID,
        //     createdAt: createdAt,
        //     endedAt: Date(),
        //     endedReason: endedReason,
        //     turnCount: getTurnCount(),
        //     summary: summary,
        //     messages: messages
        // )
    }

    /// Generate a brief summary of the session
    private func generateSessionSummary() -> String {
        guard !messages.isEmpty else { return "Empty session" }

        let turnCount = getTurnCount()
        let tokenCount = getTokenCount()
        let duration = Date().timeIntervalSince(createdAt)
        let durationMinutes = Int(duration / 60)

        // Get first user message for context
        let firstUserMessage = messages.first { $0.role == .user }?.content ?? "Unknown"
        let preview = String(firstUserMessage.prefix(50))

        return "\(turnCount) turns, \(tokenCount) tokens, \(durationMinutes) min — \(preview)..."
    }
}
