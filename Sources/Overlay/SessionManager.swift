//
//  SessionManager.swift
//  Foundation Model Router
//
//  Manages chat session lifecycle, timeout logic, and context persistence.
//

import Foundation
import Models

/// Session metadata and context
public struct ChatSession: Sendable, Codable {
    public let id: UUID
    public let createdAt: Date
    public var lastActivityAt: Date
    public var messages: [ChatMessage]
    public var metadata: SessionMetadata

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        lastActivityAt: Date = Date(),
        messages: [ChatMessage] = [],
        metadata: SessionMetadata = SessionMetadata()
    ) {
        self.id = id
        self.createdAt = createdAt
        self.lastActivityAt = lastActivityAt
        self.messages = messages
        self.metadata = metadata
    }

    /// Total token count estimate for the session
    public var estimatedTokenCount: Int {
        return messages.reduce(0) { $0 + ($1.estimatedTokenCount ?? 0) }
    }

    /// Turn count (user/assistant pairs)
    public var turnCount: Int {
        return messages.filter { $0.role == .user }.count
    }
}

/// Metadata associated with a session
public struct SessionMetadata: Sendable, Codable {
    public var currentTier: ModelTier?
    public var lastRoutingDecision: String?
    public var compressionCount: Int

    public init(
        currentTier: ModelTier? = nil,
        lastRoutingDecision: String? = nil,
        compressionCount: Int = 0
    ) {
        self.currentTier = currentTier
        self.lastRoutingDecision = lastRoutingDecision
        self.compressionCount = compressionCount
    }
}

/// A single chat message with metadata
public struct ChatMessage: Sendable, Codable, Identifiable {
    public let id: UUID
    public let role: MessageRole
    public let content: String
    public let timestamp: Date
    public var modelAttribution: String?
    public var routingDecisionSummary: String?
    public var estimatedTokenCount: Int?
    public var error: String?

    public init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        timestamp: Date = Date(),
        modelAttribution: String? = nil,
        routingDecisionSummary: String? = nil,
        estimatedTokenCount: Int? = nil,
        error: String? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.modelAttribution = modelAttribution
        self.routingDecisionSummary = routingDecisionSummary
        self.estimatedTokenCount = estimatedTokenCount
        self.error = error
    }
}

/// Session timeout configuration
public enum SessionTimeout: Int, Sendable, CaseIterable, Identifiable {
    public var id: Int { self.rawValue }

    case fiveMinutes = 5
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case sixtyMinutes = 60
    case never = 0

    public var displayName: String {
        switch self {
        case .fiveMinutes:
            return "5 minutes"
        case .fifteenMinutes:
            return "15 minutes"
        case .thirtyMinutes:
            return "30 minutes"
        case .sixtyMinutes:
            return "60 minutes"
        case .never:
            return "Never"
        }
    }

    public var timeInterval: TimeInterval? {
        guard self != .never else { return nil }
        return TimeInterval(self.rawValue * 60)
    }
}

/// Manages chat session lifecycle and timeout logic
@MainActor
public class SessionManager: ObservableObject {
    // MARK: - Published Properties

    @Published public private(set) var currentSession: ChatSession
    @Published public private(set) var isTimedOut: Bool = false
    @Published public private(set) var savedSessions: [ChatSession] = []

    // MARK: - Configuration

    public var timeoutDuration: SessionTimeout = .thirtyMinutes {
        didSet {
            updateTimeoutTimer()
        }
    }

    // Hard limits
    public static let maxTurns = 500
    public static let maxTokens = 50_000

    // MARK: - Private State

    private var timeoutTimer: Timer?
    private var windowHiddenAt: Date?
    private var isWindowVisible: Bool = false

    // UserDefaults keys
    private let currentSessionKey = "SessionManager.CurrentSession"
    private let savedSessionsKey = "SessionManager.SavedSessions"
    private let timeoutDurationKey = "SessionManager.TimeoutDuration"

    // MARK: - Initialization

    public init() {
        self.currentSession = ChatSession()
        loadConfiguration()
    }

    // MARK: - Session Management

    /// Add a user message to the session
    public func addUserMessage(_ content: String) {
        let message = ChatMessage(role: .user, content: content)
        currentSession.messages.append(message)
        currentSession.lastActivityAt = Date()
        updateActivity()
        saveCurrentSession()
    }

    /// Add an assistant message with routing metadata
    public func addAssistantMessage(
        content: String,
        modelAttribution: String?,
        routingDecisionSummary: String?,
        estimatedTokenCount: Int?
    ) {
        let message = ChatMessage(
            role: .assistant,
            content: content,
            modelAttribution: modelAttribution,
            routingDecisionSummary: routingDecisionSummary,
            estimatedTokenCount: estimatedTokenCount
        )
        currentSession.messages.append(message)
        currentSession.lastActivityAt = Date()
        updateActivity()
        saveCurrentSession()
    }

    /// Add an error message
    public func addErrorMessage(_ error: String, role: MessageRole = .assistant) {
        let message = ChatMessage(
            role: role,
            content: "",
            error: error
        )
        currentSession.messages.append(message)
        currentSession.lastActivityAt = Date()
        updateActivity()
        saveCurrentSession()
    }

    /// Clear the current session (Cmd+K)
    public func clearSession() {
        // Save current session before clearing
        if !currentSession.messages.isEmpty {
            savedSessions.insert(currentSession, at: 0)
            saveSavedSessions()
        }

        // Create new session
        currentSession = ChatSession()
        isTimedOut = false
        saveCurrentSession()
    }

    /// Resume a saved session
    public func resumeSession(_ session: ChatSession) {
        currentSession = session
        isTimedOut = false
        updateActivity()
    }

    /// Check if session has reached hard limits
    public func hasReachedHardLimits() -> (exceeded: Bool, reason: String?) {
        if currentSession.turnCount >= Self.maxTurns {
            return (true, "Session limit reached: \(Self.maxTurns) turns")
        }
        if currentSession.estimatedTokenCount >= Self.maxTokens {
            return (true, "Session limit reached: \(Self.maxTokens) tokens")
        }
        return (false, nil)
    }

    /// Get messages in API format
    public func getMessages() -> [Message] {
        return currentSession.messages
            .filter { $0.error == nil }
            .map { Message(role: $0.role, content: $0.content) }
    }

    // MARK: - Window Visibility Management

    /// Called when overlay window is shown
    public func onWindowShown() {
        isWindowVisible = true
        windowHiddenAt = nil

        // Resume session if timed out
        if isTimedOut {
            isTimedOut = false
        }

        // Stop timeout timer
        timeoutTimer?.invalidate()
        timeoutTimer = nil
    }

    /// Called when overlay window is hidden
    public func onWindowHidden() {
        isWindowVisible = false
        windowHiddenAt = Date()

        // Start timeout timer
        updateTimeoutTimer()
    }

    // MARK: - Private Helpers

    private func updateActivity() {
        currentSession.lastActivityAt = Date()

        // Reset timeout if window is visible
        if isWindowVisible {
            isTimedOut = false
        }
    }

    private func updateTimeoutTimer() {
        // Invalidate existing timer
        timeoutTimer?.invalidate()
        timeoutTimer = nil

        // Don't create timer if window is visible or timeout is disabled
        guard !isWindowVisible, let interval = timeoutDuration.timeInterval else {
            return
        }

        // Create new timer
        timeoutTimer = Timer.scheduledTimer(
            withTimeInterval: interval,
            repeats: false
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTimeout()
            }
        }
    }

    private func handleTimeout() {
        guard !isWindowVisible else { return }

        // Mark session as timed out
        isTimedOut = true

        // Save current session
        if !currentSession.messages.isEmpty {
            savedSessions.insert(currentSession, at: 0)

            // Keep only last 10 sessions
            if savedSessions.count > 10 {
                savedSessions = Array(savedSessions.prefix(10))
            }

            saveSavedSessions()
        }

        // Create new session
        currentSession = ChatSession()
        saveCurrentSession()
    }

    // MARK: - Persistence

    private func loadConfiguration() {
        // Load timeout duration
        if let rawValue = UserDefaults.standard.object(forKey: timeoutDurationKey) as? Int,
           let timeout = SessionTimeout(rawValue: rawValue) {
            timeoutDuration = timeout
        }

        // Load saved sessions
        if let data = UserDefaults.standard.data(forKey: savedSessionsKey),
           let sessions = try? JSONDecoder().decode([ChatSession].self, from: data) {
            savedSessions = sessions
        }

        // Load current session (for cross-launch persistence)
        if let data = UserDefaults.standard.data(forKey: currentSessionKey),
           let session = try? JSONDecoder().decode(ChatSession.self, from: data) {
            // Only restore if recent (within 1 hour)
            if Date().timeIntervalSince(session.lastActivityAt) < 3600 {
                currentSession = session
            }
        }
    }

    private func saveCurrentSession() {
        if let data = try? JSONEncoder().encode(currentSession) {
            UserDefaults.standard.set(data, forKey: currentSessionKey)
        }
    }

    private func saveSavedSessions() {
        if let data = try? JSONEncoder().encode(savedSessions) {
            UserDefaults.standard.set(data, forKey: savedSessionsKey)
        }
    }

    public func saveConfiguration() {
        UserDefaults.standard.set(timeoutDuration.rawValue, forKey: timeoutDurationKey)
    }
}
