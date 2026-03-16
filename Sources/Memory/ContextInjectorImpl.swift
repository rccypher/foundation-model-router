//
//  ContextInjectorImpl.swift
//  Foundation Model Router
//
//  Tier-aware memory context injection and history compression.
//  Implements FR-230-234.
//

import Foundation
import Models
import Providers

/// Context injection result
public struct InjectionContext: Sendable {
    public let augmentedSystemPrompt: String
    public let memoriesUsed: [String] // Memory IDs
    public let tokensBudgeted: Int
    public let tokensUsed: Int
    public let retrievalTimeMs: Double

    public init(
        augmentedSystemPrompt: String,
        memoriesUsed: [String],
        tokensBudgeted: Int,
        tokensUsed: Int,
        retrievalTimeMs: Double
    ) {
        self.augmentedSystemPrompt = augmentedSystemPrompt
        self.memoriesUsed = memoriesUsed
        self.tokensBudgeted = tokensBudgeted
        self.tokensUsed = tokensUsed
        self.retrievalTimeMs = retrievalTimeMs
    }
}

/// Compressed session turns
public struct CompressedHistory: Sendable {
    public let summary: String
    public let recentTurns: [SessionTurn]
    public let compressionRatio: Double

    public init(summary: String, recentTurns: [SessionTurn], compressionRatio: Double) {
        self.summary = summary
        self.recentTurns = recentTurns
        self.compressionRatio = compressionRatio
    }
}

/// Context injector for tier-aware memory retrieval
public actor ContextInjectorImpl {

    // MARK: - Properties

    private let vectorIndex: VectorIndexManager
    private let providerFactory: ProviderFactory?

    // Tier-specific budgets (FR-230)
    private let tierBudgets: [ModelTier: Int] = [
        .tier1: 200,
        .tier2: 500,
        .tier3: 1000,
        .tier4: 2000
    ]

    // MARK: - Initialization

    public init(vectorIndex: VectorIndexManager, providerFactory: ProviderFactory? = nil) {
        self.vectorIndex = vectorIndex
        self.providerFactory = providerFactory
    }

    // MARK: - Context Retrieval

    /// Retrieve and inject memory context for a query
    /// - Parameters:
    ///   - query: User query
    ///   - tier: Target model tier
    ///   - timeout: Timeout in seconds (default 0.05s = 50ms)
    /// - Returns: Injection context with augmented system prompt
    public func retrieveContext(
        for query: String,
        tier: ModelTier,
        timeout: TimeInterval = 0.05
    ) async throws -> InjectionContext {
        let startTime = Date()

        // Get tier budget
        let budget = tierBudgets[tier] ?? 200

        // Retrieve relevant memories with timeout
        var searchResults: [SearchResult] = []
        do {
            searchResults = try await vectorIndex.search(query: query, topK: 20, timeout: timeout)
        } catch {
            // Timeout or error: return empty context
            return InjectionContext(
                augmentedSystemPrompt: "",
                memoriesUsed: [],
                tokensBudgeted: budget,
                tokensUsed: 0,
                retrievalTimeMs: Date().timeIntervalSince(startTime) * 1000
            )
        }

        // Format memories for tier
        let formattedContext = formatMemoriesForTier(
            memories: searchResults.map { $0.memory },
            tier: tier,
            budget: budget
        )

        let retrievalTime = Date().timeIntervalSince(startTime) * 1000

        return InjectionContext(
            augmentedSystemPrompt: formattedContext.text,
            memoriesUsed: formattedContext.memoryIds,
            tokensBudgeted: budget,
            tokensUsed: formattedContext.tokensUsed,
            retrievalTimeMs: retrievalTime
        )
    }

    /// Inject memories into system prompt
    /// - Parameters:
    ///   - systemPrompt: Original system prompt (optional)
    ///   - memories: Formatted memory context
    ///   - tier: Target tier
    /// - Returns: Augmented system prompt
    public func injectIntoSystemPrompt(
        _ systemPrompt: String?,
        memories: String,
        tier: ModelTier
    ) -> String {
        guard !memories.isEmpty else {
            return systemPrompt ?? ""
        }

        let memorySection = """

        # Relevant Context
        \(memories)
        """

        if let existing = systemPrompt {
            return existing + memorySection
        } else {
            return memorySection
        }
    }

    // MARK: - History Compression

    /// Compress history on tier downgrade (FR-234)
    /// - Parameters:
    ///   - oldTier: Previous tier
    ///   - newTier: New (downgraded) tier
    ///   - sessionTurns: All session turns
    /// - Returns: Compressed history with summary + recent turns
    public func compressHistoryOnTierDowngrade(
        oldTier: ModelTier,
        newTier: ModelTier,
        sessionTurns: [SessionTurn]
    ) async throws -> CompressedHistory {
        // Only compress on downgrade
        guard newTier.rawValue < oldTier.rawValue else {
            return CompressedHistory(
                summary: "",
                recentTurns: sessionTurns,
                compressionRatio: 1.0
            )
        }

        // Keep 3 most recent turns verbatim
        let recentCount = min(3, sessionTurns.count)
        let recentTurns = Array(sessionTurns.suffix(recentCount))
        let turnsToCompress = Array(sessionTurns.prefix(sessionTurns.count - recentCount))

        guard !turnsToCompress.isEmpty else {
            return CompressedHistory(
                summary: "",
                recentTurns: recentTurns,
                compressionRatio: 1.0
            )
        }

        // Calculate original tokens
        let originalTokens = turnsToCompress.reduce(0) { sum, turn in
            sum + TokenCounter.estimateTokens(for: turn.content)
        }

        // Try Tier 1 compression
        if #available(macOS 26, *), let factory = providerFactory {
            if let summary = try? await compressWithTier1(turns: turnsToCompress, factory: factory) {
                let summaryTokens = TokenCounter.estimateTokens(for: summary)
                return CompressedHistory(
                    summary: summary,
                    recentTurns: recentTurns,
                    compressionRatio: Double(originalTokens) / Double(max(summaryTokens, 1))
                )
            }
        }

        // Fallback: Tier 2 compression
        if let factory = providerFactory {
            if let summary = try? await compressWithTier2(turns: turnsToCompress, factory: factory) {
                let summaryTokens = TokenCounter.estimateTokens(for: summary)
                return CompressedHistory(
                    summary: summary,
                    recentTurns: recentTurns,
                    compressionRatio: Double(originalTokens) / Double(max(summaryTokens, 1))
                )
            }
        }

        // Fallback: Hard truncation
        let truncatedSummary = "Previous conversation history truncated due to context limits."
        return CompressedHistory(
            summary: truncatedSummary,
            recentTurns: recentTurns,
            compressionRatio: Double(originalTokens) / 10.0
        )
    }

    // MARK: - Private Methods

    /// Format memories for specific tier
    private func formatMemoriesForTier(
        memories: [Memory],
        tier: ModelTier,
        budget: Int
    ) -> (text: String, memoryIds: [String], tokensUsed: Int) {
        var result = ""
        var memoryIds: [String] = []
        var tokensUsed = 0

        switch tier {
        case .tier1:
            // Tier 1: Max 200 tokens, high-confidence facts only
            let highConfidence = memories.filter { $0.confidence > 0.8 }
            for memory in highConfidence {
                let line = memory.content
                let tokens = TokenCounter.estimateTokens(for: line)

                if tokensUsed + tokens > budget {
                    break
                }

                result += line + "; "
                memoryIds.append(memory.id)
                tokensUsed += tokens
            }

            return (result.isEmpty ? "" : "Recent facts: \(result)", memoryIds, tokensUsed)

        case .tier2:
            // Tier 2: Max 500 tokens, bullet-list with category tags
            for memory in memories {
                let line = "• [\(memory.category.rawValue)] \(memory.content)\n"
                let tokens = TokenCounter.estimateTokens(for: line)

                if tokensUsed + tokens > budget {
                    break
                }

                result += line
                memoryIds.append(memory.id)
                tokensUsed += tokens
            }

            return (result, memoryIds, tokensUsed)

        case .tier3:
            // Tier 3: Max 1000 tokens, structured with confidence
            for memory in memories {
                let line = """
                [\(memory.category.rawValue)] \(memory.content)
                  Confidence: \(String(format: "%.1f", memory.confidence * 100))%, Relevance: \(String(format: "%.1f", memory.relevance * 100))%

                """
                let tokens = TokenCounter.estimateTokens(for: line)

                if tokensUsed + tokens > budget {
                    break
                }

                result += line
                memoryIds.append(memory.id)
                tokensUsed += tokens
            }

            return (result, memoryIds, tokensUsed)

        case .tier4:
            // Tier 4: Max 2000 tokens, full memory graph
            for memory in memories {
                let line = """
                {
                  id: \(memory.id),
                  category: \(memory.category.rawValue),
                  content: "\(memory.content)",
                  confidence: \(memory.confidence),
                  relevance: \(memory.relevance),
                  source: \(memory.source)
                }

                """
                let tokens = TokenCounter.estimateTokens(for: line)

                if tokensUsed + tokens > budget {
                    break
                }

                result += line
                memoryIds.append(memory.id)
                tokensUsed += tokens
            }

            return (result, memoryIds, tokensUsed)
        }
    }

    /// Compress history using Tier 1
    @available(macOS 26, *)
    private func compressWithTier1(turns: [SessionTurn], factory: ProviderFactory) async throws -> String {
        let provider = try await factory.provider(for: .tier1)

        // Build compression prompt
        let conversationText = turns.map { turn in
            "\(turn.role): \(turn.content)"
        }.joined(separator: "\n")

        let prompt = """
        Summarize the following conversation in ≤200 tokens. Focus on key decisions, facts, and context.

        \(conversationText)
        """

        let messages = [Message(role: .user, content: prompt)]

        var summary = ""
        let stream = try await provider.sendQuery(
            messages: messages,
            systemPrompt: "You are a conversation summarizer.",
            maxTokens: 250,
            temperature: 0.3
        )

        for try await chunk in stream {
            if case .token(let text) = chunk {
                summary += text
            }
        }

        return summary
    }

    /// Compress history using Tier 2 (fallback)
    private func compressWithTier2(turns: [SessionTurn], factory: ProviderFactory) async throws -> String {
        let provider = try await factory.provider(for: .tier2)

        let conversationText = turns.map { turn in
            "\(turn.role): \(turn.content)"
        }.joined(separator: "\n")

        let prompt = """
        Summarize the following conversation in ≤200 tokens. Focus on key decisions, facts, and context.

        \(conversationText)
        """

        let messages = [Message(role: .user, content: prompt)]

        var summary = ""
        let stream = try await provider.sendQuery(
            messages: messages,
            systemPrompt: "You are a conversation summarizer.",
            maxTokens: 250,
            temperature: 0.3
        )

        for try await chunk in stream {
            if case .token(let text) = chunk {
                summary += text
            }
        }

        return summary
    }
}
