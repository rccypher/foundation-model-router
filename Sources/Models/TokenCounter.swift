//
//  TokenCounter.swift
//  Foundation Model Router
//
//  Token estimation and context window management.
//

import Foundation

/// Utility for token counting and context window management
public enum TokenCounter {
    // MARK: - Context Limits

    /// Get the context window limit for a specific tier
    public static func contextLimit(for tier: ModelTier) -> Int {
        switch tier {
        case .tier1:
            return 8_192 // On-device model conservative estimate
        case .tier2, .tier3, .tier4:
            return 200_000 // Claude models all support 200K context
        }
    }

    // MARK: - Token Estimation

    /// Estimate token count for a string (conservative approximation)
    /// Uses ~4 characters per token heuristic
    public static func estimateTokens(for text: String) -> Int {
        // Simple approximation: 1 token ≈ 4 characters
        // This is conservative and errs on the side of overestimating
        let characterCount = text.count
        let estimatedTokens = (characterCount + 3) / 4 // Round up

        // Add overhead for whitespace and punctuation
        let overhead = max(1, estimatedTokens / 20) // 5% overhead
        return estimatedTokens + overhead
    }

    /// Estimate token count for a conversation
    public static func estimateTokens(
        for messages: [Message],
        systemPrompt: String? = nil
    ) -> Int {
        var total = 0

        // System prompt tokens
        if let systemPrompt = systemPrompt {
            total += estimateTokens(for: systemPrompt)
            total += 4 // System message overhead
        }

        // Message tokens
        for message in messages {
            total += estimateTokens(for: message.content)
            total += 4 // Message formatting overhead (role, etc.)
        }

        // Conversation structure overhead
        total += 3 // Base conversation overhead

        return total
    }

    // MARK: - Context Fitting

    /// Check if messages fit within the context window for a tier
    public static func fitsInContext(
        messages: [Message],
        tier: ModelTier,
        systemPrompt: String? = nil,
        maxOutputTokens: Int = 4096
    ) -> Bool {
        let inputTokens = estimateTokens(for: messages, systemPrompt: systemPrompt)
        let contextLimit = self.contextLimit(for: tier)

        return (inputTokens + maxOutputTokens) <= contextLimit
    }

    /// Truncate messages to fit within context window
    /// Preserves the most recent messages and removes oldest messages first
    public static func truncateToFit(
        messages: [Message],
        tier: ModelTier,
        systemPrompt: String? = nil,
        maxOutputTokens: Int = 4096,
        preserveRecent: Int = 3
    ) -> [Message] {
        let contextLimit = self.contextLimit(for: tier)
        let targetInputTokens = contextLimit - maxOutputTokens

        // Always preserve the most recent N messages
        let preserveCount = min(preserveRecent, messages.count)
        let preservedMessages = Array(messages.suffix(preserveCount))

        // If preserved messages already fit, return them
        let preservedTokens = estimateTokens(for: preservedMessages, systemPrompt: systemPrompt)
        if preservedTokens <= targetInputTokens {
            // Try to add older messages
            var result = preservedMessages
            var currentTokens = preservedTokens

            // Work backwards from the preserved messages
            let candidateMessages = Array(messages.prefix(messages.count - preserveCount).reversed())

            for message in candidateMessages {
                let messageTokens = estimateTokens(for: message.content) + 4
                if currentTokens + messageTokens <= targetInputTokens {
                    result.insert(message, at: 0)
                    currentTokens += messageTokens
                } else {
                    break
                }
            }

            return result
        } else {
            // Even preserved messages don't fit - return as many as possible
            var result: [Message] = []
            var currentTokens = systemPrompt.map { estimateTokens(for: $0) + 4 } ?? 0

            for message in preservedMessages {
                let messageTokens = estimateTokens(for: message.content) + 4
                if currentTokens + messageTokens <= targetInputTokens {
                    result.append(message)
                    currentTokens += messageTokens
                } else {
                    break
                }
            }

            return result
        }
    }

    // MARK: - Compression Utilities

    /// Calculate token savings from compression
    public static func compressionSavings(from messages: [Message], to summary: String) -> Int {
        let originalTokens = estimateTokens(for: messages)
        let compressedTokens = estimateTokens(for: summary)
        return max(0, originalTokens - compressedTokens)
    }

    /// Determine if message history should be compressed
    public static func shouldCompress(
        messages: [Message],
        tier: ModelTier,
        threshold: Double = 0.75
    ) -> Bool {
        let tokens = estimateTokens(for: messages)
        let contextLimit = self.contextLimit(for: tier)

        // Compress if using more than threshold% of context
        return Double(tokens) > (Double(contextLimit) * threshold)
    }
}

// MARK: - Context Window Info

/// Information about context window usage
public struct ContextWindowInfo: Sendable {
    public let maxTokens: Int
    public let inputTokens: Int
    public let outputTokens: Int

    public var remainingTokens: Int {
        return max(0, maxTokens - inputTokens - outputTokens)
    }

    public var usagePercentage: Double {
        let used = inputTokens + outputTokens
        return (Double(used) / Double(maxTokens)) * 100.0
    }

    public var isNearCapacity: Bool {
        return usagePercentage > 90.0
    }

    public var isExceeded: Bool {
        return (inputTokens + outputTokens) > maxTokens
    }

    public init(maxTokens: Int, inputTokens: Int, outputTokens: Int) {
        self.maxTokens = maxTokens
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    /// Create context window info for a specific tier and message set
    public static func forTier(
        _ tier: ModelTier,
        messages: [Message],
        systemPrompt: String? = nil,
        maxOutputTokens: Int = 4096
    ) -> ContextWindowInfo {
        let maxTokens = TokenCounter.contextLimit(for: tier)
        let inputTokens = TokenCounter.estimateTokens(for: messages, systemPrompt: systemPrompt)

        return ContextWindowInfo(
            maxTokens: maxTokens,
            inputTokens: inputTokens,
            outputTokens: maxOutputTokens
        )
    }
}
