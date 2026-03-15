//
//  TokenCounterTests.swift
//  Foundation Model Router Tests
//
//  Tests for token counting and context window management.
//

import XCTest
@testable import FoundationModelRouter

final class TokenCounterTests: XCTestCase {
    // MARK: - Context Limit Tests

    func testContextLimits() {
        XCTAssertEqual(TokenCounter.contextLimit(for: .tier1), 8_192)
        XCTAssertEqual(TokenCounter.contextLimit(for: .tier2), 200_000)
        XCTAssertEqual(TokenCounter.contextLimit(for: .tier3), 200_000)
        XCTAssertEqual(TokenCounter.contextLimit(for: .tier4), 200_000)
    }

    // MARK: - Token Estimation Tests

    func testEstimateTokensForString() {
        let shortText = "Hello world"
        let tokens = TokenCounter.estimateTokens(for: shortText)

        // Should be approximately 2 tokens (conservative estimate)
        XCTAssertGreaterThan(tokens, 0)
        XCTAssertLessThan(tokens, 10)
    }

    func testEstimateTokensForLongString() {
        let longText = String(repeating: "word ", count: 1000)
        let tokens = TokenCounter.estimateTokens(for: longText)

        // Should be approximately 1000 tokens
        XCTAssertGreaterThan(tokens, 900)
        XCTAssertLessThan(tokens, 1500)
    }

    func testEstimateTokensForMessages() {
        let messages = [
            Message(role: .user, content: "Hello, how are you?"),
            Message(role: .assistant, content: "I'm doing well, thank you!"),
            Message(role: .user, content: "That's great to hear.")
        ]

        let tokens = TokenCounter.estimateTokens(for: messages, systemPrompt: nil)

        // Each message has ~4 tokens overhead plus content
        // Total should be > 3 messages * 4 overhead = 12
        XCTAssertGreaterThan(tokens, 12)
        XCTAssertLessThan(tokens, 100)
    }

    func testEstimateTokensWithSystemPrompt() {
        let messages = [
            Message(role: .user, content: "Hello")
        ]

        let systemPrompt = "You are a helpful assistant."

        let tokens = TokenCounter.estimateTokens(for: messages, systemPrompt: systemPrompt)

        // Should include system prompt tokens
        let tokensWithoutSystem = TokenCounter.estimateTokens(for: messages, systemPrompt: nil)
        XCTAssertGreaterThan(tokens, tokensWithoutSystem)
    }

    // MARK: - Context Fitting Tests

    func testFitsInContext() {
        let messages = [
            Message(role: .user, content: "Short message")
        ]

        // Should easily fit in any tier
        XCTAssertTrue(TokenCounter.fitsInContext(messages: messages, tier: .tier1))
        XCTAssertTrue(TokenCounter.fitsInContext(messages: messages, tier: .tier2))
        XCTAssertTrue(TokenCounter.fitsInContext(messages: messages, tier: .tier3))
        XCTAssertTrue(TokenCounter.fitsInContext(messages: messages, tier: .tier4))
    }

    func testDoesNotFitInContext() {
        // Create a very long message
        let longContent = String(repeating: "word ", count: 10_000)
        let messages = [
            Message(role: .user, content: longContent)
        ]

        // Should not fit in Tier 1 (8K context)
        XCTAssertFalse(TokenCounter.fitsInContext(messages: messages, tier: .tier1, maxOutputTokens: 4096))

        // Should fit in Tier 2+ (200K context)
        XCTAssertTrue(TokenCounter.fitsInContext(messages: messages, tier: .tier2, maxOutputTokens: 4096))
    }

    // MARK: - Truncation Tests

    func testTruncateToFitNoTruncationNeeded() {
        let messages = [
            Message(role: .user, content: "Hello"),
            Message(role: .assistant, content: "Hi"),
            Message(role: .user, content: "How are you?")
        ]

        let truncated = TokenCounter.truncateToFit(
            messages: messages,
            tier: .tier1,
            preserveRecent: 3
        )

        // Should return all messages unchanged
        XCTAssertEqual(truncated.count, messages.count)
    }

    func testTruncateToFitRemovesOldest() {
        // Create many messages
        var messages: [Message] = []
        for i in 0..<100 {
            messages.append(Message(role: .user, content: String(repeating: "word ", count: 100)))
            messages.append(Message(role: .assistant, content: String(repeating: "word ", count: 100)))
        }

        let truncated = TokenCounter.truncateToFit(
            messages: messages,
            tier: .tier1,
            maxOutputTokens: 4096,
            preserveRecent: 3
        )

        // Should have fewer messages than original
        XCTAssertLessThan(truncated.count, messages.count)

        // Should preserve the last 3 messages
        XCTAssertEqual(truncated.suffix(3).map { $0.content }, messages.suffix(3).map { $0.content })

        // Should fit in context now
        XCTAssertTrue(TokenCounter.fitsInContext(messages: truncated, tier: .tier1, maxOutputTokens: 4096))
    }

    func testTruncatePreservesRecentMessages() {
        var messages: [Message] = []

        // Add old messages
        for i in 0..<10 {
            messages.append(Message(role: .user, content: "Old message \(i)"))
        }

        // Add recent messages
        messages.append(Message(role: .user, content: "Recent 1"))
        messages.append(Message(role: .assistant, content: "Recent 2"))
        messages.append(Message(role: .user, content: "Recent 3"))

        let truncated = TokenCounter.truncateToFit(
            messages: messages,
            tier: .tier1,
            preserveRecent: 3
        )

        // Last 3 messages should be preserved
        let lastThree = truncated.suffix(3)
        XCTAssertEqual(lastThree.map { $0.content }, ["Recent 1", "Recent 2", "Recent 3"])
    }

    // MARK: - Compression Tests

    func testCompressionSavings() {
        let messages = [
            Message(role: .user, content: "What is the capital of France?"),
            Message(role: .assistant, content: "The capital of France is Paris."),
            Message(role: .user, content: "What is its population?"),
            Message(role: .assistant, content: "Paris has a population of approximately 2.1 million people.")
        ]

        let compressedSummary = "Discussion about Paris, France's capital and population."

        let savings = TokenCounter.compressionSavings(
            from: messages,
            to: compressedSummary
        )

        XCTAssertGreaterThan(savings, 0)
    }

    func testShouldCompress() {
        // Small message list should not need compression
        let smallMessages = [
            Message(role: .user, content: "Hello"),
            Message(role: .assistant, content: "Hi")
        ]

        XCTAssertFalse(TokenCounter.shouldCompress(messages: smallMessages, tier: .tier1))

        // Large message list should need compression
        var largeMessages: [Message] = []
        for _ in 0..<100 {
            largeMessages.append(Message(role: .user, content: String(repeating: "word ", count: 50)))
        }

        XCTAssertTrue(TokenCounter.shouldCompress(messages: largeMessages, tier: .tier1))
    }

    // MARK: - Context Window Info Tests

    func testContextWindowInfo() {
        let messages = [
            Message(role: .user, content: "Test message")
        ]

        let info = ContextWindowInfo.forTier(
            .tier1,
            messages: messages,
            maxOutputTokens: 4096
        )

        XCTAssertEqual(info.maxTokens, 8_192)
        XCTAssertGreaterThan(info.inputTokens, 0)
        XCTAssertEqual(info.outputTokens, 4096)
        XCTAssertGreaterThan(info.remainingTokens, 0)
    }

    func testContextWindowUsagePercentage() {
        let info = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 500,
            outputTokens: 200
        )

        XCTAssertEqual(info.usagePercentage, 70.0, accuracy: 0.1)
    }

    func testContextWindowIsNearCapacity() {
        let nearCapacity = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 850,
            outputTokens: 50
        )

        XCTAssertTrue(nearCapacity.isNearCapacity)

        let notNearCapacity = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 500,
            outputTokens: 200
        )

        XCTAssertFalse(notNearCapacity.isNearCapacity)
    }

    func testContextWindowIsExceeded() {
        let exceeded = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 800,
            outputTokens: 300
        )

        XCTAssertTrue(exceeded.isExceeded)

        let notExceeded = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 500,
            outputTokens: 400
        )

        XCTAssertFalse(notExceeded.isExceeded)
    }

    func testRemainingTokens() {
        let info = ContextWindowInfo(
            maxTokens: 1000,
            inputTokens: 300,
            outputTokens: 200
        )

        XCTAssertEqual(info.remainingTokens, 500)
    }
}
