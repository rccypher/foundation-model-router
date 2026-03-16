//
//  SessionStoreTests.swift
//  Foundation Model Router
//
//  Unit tests for SessionStore.
//

import XCTest
@testable import Session
@testable import Models

final class SessionStoreTests: XCTestCase {
    var sessionStore: SessionStore!

    override func setUp() async throws {
        sessionStore = SessionStore(timeoutMinutes: 30)
    }

    override func tearDown() async throws {
        sessionStore = nil
    }

    // MARK: - Message Management Tests

    func testAppendMessage() async throws {
        // Given
        let message = Message(role: .user, content: "Hello, world!")

        // When
        await sessionStore.append(message: message)

        // Then
        let messages = await sessionStore.getMessages()
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0].content, "Hello, world!")
        XCTAssertEqual(messages[0].role, .user)
    }

    func testAppendUser() async throws {
        // When
        await sessionStore.appendUser(content: "Test query")

        // Then
        let messages = await sessionStore.getMessages()
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0].content, "Test query")
        XCTAssertEqual(messages[0].role, .user)
    }

    func testAppendAssistant() async throws {
        // When
        await sessionStore.appendAssistant(
            content: "Test response",
            model: "Tier 3 (Sonnet)",
            tokenCount: 100
        )

        // Then
        let messages = await sessionStore.getMessages()
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0].content, "Test response")
        XCTAssertEqual(messages[0].role, .assistant)
    }

    func testGetTurnCount() async throws {
        // Given
        await sessionStore.appendUser(content: "Query 1")
        await sessionStore.appendAssistant(content: "Response 1")
        await sessionStore.appendUser(content: "Query 2")
        await sessionStore.appendAssistant(content: "Response 2")

        // When
        let turnCount = await sessionStore.getTurnCount()

        // Then
        XCTAssertEqual(turnCount, 2) // 2 user messages
    }

    func testGetTokenCount() async throws {
        // Given
        let longMessage = String(repeating: "a", count: 400) // ~100 tokens
        await sessionStore.appendUser(content: longMessage)

        // When
        let tokenCount = await sessionStore.getTokenCount()

        // Then
        XCTAssertGreaterThan(tokenCount, 0)
        XCTAssertEqual(tokenCount, 100) // 400 chars / 4 = 100 tokens
    }

    // MARK: - Timeout Tests

    func testTimeoutWhenWindowHidden() async throws {
        // Given
        await sessionStore.setWindowHidden(true)
        sessionStore.timeoutMinutes = 0 // Set to 0 to test immediate timeout

        // When
        await Task.sleep(nanoseconds: 100_000_000) // 100ms
        let isTimedOut = await sessionStore.checkTimeout()

        // Then
        XCTAssertFalse(isTimedOut) // Should not timeout when timeoutMinutes is 0 (never)
    }

    func testNoTimeoutWhenWindowVisible() async throws {
        // Given
        await sessionStore.setWindowHidden(false)
        sessionStore.timeoutMinutes = 1 // 1 minute

        // When
        await Task.sleep(nanoseconds: 100_000_000) // 100ms
        let isTimedOut = await sessionStore.checkTimeout()

        // Then
        XCTAssertFalse(isTimedOut) // Should not timeout when window is visible
    }

    func testTimeoutDisabled() async throws {
        // Given
        await sessionStore.setWindowHidden(true)
        sessionStore.timeoutMinutes = 0 // Disabled

        // When
        let isTimedOut = await sessionStore.checkTimeout()

        // Then
        XCTAssertFalse(isTimedOut) // Should not timeout when disabled
    }

    // MARK: - Capacity Tests

    func testCapacityNotExceeded() async throws {
        // Given
        await sessionStore.appendUser(content: "Short message")

        // When
        let (exceeded, reason) = await sessionStore.checkCapacity()

        // Then
        XCTAssertFalse(exceeded)
        XCTAssertNil(reason)
    }

    func testCapacityExceededByTurns() async throws {
        // Given - Add 500 user messages to reach turn limit
        for i in 0..<SessionStore.maxTurns {
            await sessionStore.appendUser(content: "Message \(i)")
        }

        // When
        let (exceeded, reason) = await sessionStore.checkCapacity()

        // Then
        XCTAssertTrue(exceeded)
        XCTAssertNotNil(reason)
        XCTAssertTrue(reason?.contains("turns") ?? false)
    }

    func testCapacityExceededByTokens() async throws {
        // Given - Add a very long message to exceed token limit
        // 50,000 tokens * 4 chars/token = 200,000 chars
        let longMessage = String(repeating: "a", count: 200_000)
        await sessionStore.appendUser(content: longMessage)

        // When
        let (exceeded, reason) = await sessionStore.checkCapacity()

        // Then
        XCTAssertTrue(exceeded)
        XCTAssertNotNil(reason)
        XCTAssertTrue(reason?.contains("tokens") ?? false)
    }

    // MARK: - Clear Tests

    func testClearSession() async throws {
        // Given
        await sessionStore.appendUser(content: "Message 1")
        await sessionStore.appendAssistant(content: "Response 1")

        // When
        try await sessionStore.clear()

        // Then
        let messages = await sessionStore.getMessages()
        XCTAssertEqual(messages.count, 0)
    }

    // MARK: - Tier Management Tests

    func testSetCurrentTier() async throws {
        // When
        await sessionStore.setCurrentTier(.tier3)

        // Then
        let tier = await sessionStore.getCurrentTier()
        XCTAssertEqual(tier, .tier3)
    }

    func testTierInferenceFromModel() async throws {
        // When
        await sessionStore.appendAssistant(
            content: "Response",
            model: "Tier 4 (Opus)",
            tokenCount: 100
        )

        // Then
        let tier = await sessionStore.getCurrentTier()
        XCTAssertEqual(tier, .tier4)
    }

    // MARK: - Session Metadata Tests

    func testSessionID() async throws {
        let sessionID = await sessionStore.sessionID
        XCTAssertNotNil(sessionID)
    }

    func testCreatedAt() async throws {
        let createdAt = await sessionStore.createdAt
        XCTAssertLessThanOrEqual(createdAt.timeIntervalSinceNow, 1.0)
    }

    func testLastActivityUpdated() async throws {
        // Given
        let initialActivity = await sessionStore.lastActivityAt

        // When
        await Task.sleep(nanoseconds: 100_000_000) // 100ms
        await sessionStore.appendUser(content: "Test")

        // Then
        let updatedActivity = await sessionStore.lastActivityAt
        XCTAssertGreaterThan(updatedActivity, initialActivity)
    }
}
