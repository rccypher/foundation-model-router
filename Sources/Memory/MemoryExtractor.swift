//
//  MemoryExtractor.swift
//  Foundation Model Router
//
//  Extract facts, decisions, relationships from conversation turns.
//  Implements FR-201-205.
//

import Foundation
import Models
import Providers

/// Memory extractor with Tier 1/heuristic fallback
public actor MemoryExtractor {

    // MARK: - Properties

    private let providerFactory: ProviderFactory?
    private let store: MemoryStore
    private let timeoutSeconds: TimeInterval = 5.0

    // MARK: - Initialization

    public init(providerFactory: ProviderFactory? = nil, store: MemoryStore) {
        self.providerFactory = providerFactory
        self.store = store
    }

    // MARK: - Extraction

    /// Extract memories from a conversation turn
    /// - Parameters:
    ///   - turn: The conversation turn (role + content)
    /// - Returns: Array of extracted memories
    public func extract(from turn: (role: String, content: String)) async throws -> [Memory] {
        // Try Tier 1 extraction first if available
        if #available(macOS 26, *), let factory = providerFactory {
            if let tier1Memories = try? await extractWithTier1(turn.content, factory: factory) {
                return await deduplicate(tier1Memories)
            }
        }

        // Fallback to heuristic extraction
        let heuristicMemories = extractHeuristic(turn.content, source: turn.role)
        return await deduplicate(heuristicMemories)
    }

    // MARK: - Tier 1 Extraction

    @available(macOS 26, *)
    private func extractWithTier1(_ content: String, factory: ProviderFactory) async throws -> [Memory] {
        // Create extraction prompt
        let extractionPrompt = buildExtractionPrompt(content: content)

        // Use Tier 1 for structured extraction
        let provider = try await factory.provider(for: .tier1)

        // Build messages
        let messages = [Message(role: .user, content: extractionPrompt)]

        // Stream response with timeout
        let responseText = try await withTimeout(seconds: timeoutSeconds) {
            var fullResponse = ""
            let stream = try await provider.sendQuery(
                messages: messages,
                systemPrompt: "You are a memory extraction assistant. Extract structured facts from user text.",
                maxTokens: 500,
                temperature: 0.3
            )

            for try await chunk in stream {
                if case .token(let text) = chunk {
                    fullResponse += text
                }
            }

            return fullResponse
        }

        // Parse structured response into memories
        return parseStructuredResponse(responseText, source: "query")
    }

    /// Build extraction prompt for Tier 1
    private func buildExtractionPrompt(content: String) -> String {
        return """
        Extract key information from the following text. Return results in this format:

        FACT: <factual statement>
        DECISION: <decision made with context>
        RELATIONSHIP: <person/entity relationships>
        PROJECT: <project or initiative mentioned>
        PREFERENCE: <user preference or style>
        CONSTRAINT: <limitation or rule>

        Text:
        \(content)
        """
    }

    /// Parse structured response from Tier 1
    private func parseStructuredResponse(_ response: String, source: String) -> [Memory] {
        var memories: [Memory] = []

        let lines = response.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("FACT:") {
                let content = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .fact,
                    content: content,
                    confidence: 0.9,
                    relevance: 0.8,
                    source: source
                ))
            } else if trimmed.hasPrefix("DECISION:") {
                let content = String(trimmed.dropFirst(9)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .decisionContext,
                    content: content,
                    confidence: 0.9,
                    relevance: 0.9,
                    source: source
                ))
            } else if trimmed.hasPrefix("RELATIONSHIP:") {
                let content = String(trimmed.dropFirst(13)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .relationshipNetwork,
                    content: content,
                    confidence: 0.8,
                    relevance: 0.7,
                    source: source
                ))
            } else if trimmed.hasPrefix("PROJECT:") {
                let content = String(trimmed.dropFirst(8)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .project,
                    content: content,
                    confidence: 0.9,
                    relevance: 0.9,
                    source: source
                ))
            } else if trimmed.hasPrefix("PREFERENCE:") {
                let content = String(trimmed.dropFirst(11)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .preference,
                    content: content,
                    confidence: 0.8,
                    relevance: 0.6,
                    source: source
                ))
            } else if trimmed.hasPrefix("CONSTRAINT:") {
                let content = String(trimmed.dropFirst(11)).trimmingCharacters(in: .whitespaces)
                memories.append(createMemory(
                    category: .constraint,
                    content: content,
                    confidence: 0.9,
                    relevance: 0.8,
                    source: source
                ))
            }
        }

        return memories
    }

    // MARK: - Heuristic Extraction

    /// Heuristic-based extraction (fallback when Tier 1 unavailable)
    private func extractHeuristic(_ content: String, source: String) -> [Memory] {
        var memories: [Memory] = []

        // Facts: Look for "is", "are", "was", "were" patterns
        let factPatterns = [
            #"(\w+)\s+is\s+(.+)"#,
            #"(\w+)\s+are\s+(.+)"#,
            #"deadline\s+is\s+(.+)"#,
            #"location\s+is\s+(.+)"#
        ]

        for pattern in factPatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .fact,
                        content: match,
                        confidence: 0.7,
                        relevance: 0.6,
                        source: source
                    ))
                }
            }
        }

        // Decisions: Look for decision keywords
        let decisionPatterns = [
            #"decided\s+to\s+(.+)"#,
            #"chose\s+to\s+(.+)"#,
            #"going\s+with\s+(.+)"#,
            #"opted\s+for\s+(.+)"#
        ]

        for pattern in decisionPatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .decisionContext,
                        content: "Decided to \(match)",
                        confidence: 0.7,
                        relevance: 0.8,
                        source: source
                    ))
                }
            }
        }

        // Relationships: Look for people/entity patterns
        let relationshipPatterns = [
            #"(\w+)\s+works\s+with\s+(\w+)"#,
            #"(\w+)\s+is\s+on\s+(.+)\s+team"#,
            #"(\w+)\s+reports\s+to\s+(\w+)"#
        ]

        for pattern in relationshipPatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .relationshipNetwork,
                        content: match,
                        confidence: 0.6,
                        relevance: 0.7,
                        source: source
                    ))
                }
            }
        }

        // Projects: Look for project keywords
        let projectPatterns = [
            #"building\s+(.+)"#,
            #"working\s+on\s+(.+)\s+project"#,
            #"initiative\s+to\s+(.+)"#
        ]

        for pattern in projectPatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .project,
                        content: match,
                        confidence: 0.7,
                        relevance: 0.8,
                        source: source
                    ))
                }
            }
        }

        // Preferences: Look for preference keywords
        let preferencePatterns = [
            #"prefer\s+(.+)"#,
            #"like\s+to\s+(.+)"#,
            #"dislike\s+(.+)"#
        ]

        for pattern in preferencePatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .preference,
                        content: "Prefers \(match)",
                        confidence: 0.6,
                        relevance: 0.5,
                        source: source
                    ))
                }
            }
        }

        // Constraints: Look for limitation keywords
        let constraintPatterns = [
            #"can't\s+(.+)"#,
            #"unable\s+to\s+(.+)"#,
            #"limited\s+by\s+(.+)"#,
            #"must\s+not\s+(.+)"#
        ]

        for pattern in constraintPatterns {
            if let matches = extractMatches(content: content, pattern: pattern) {
                for match in matches {
                    memories.append(createMemory(
                        category: .constraint,
                        content: "Cannot \(match)",
                        confidence: 0.7,
                        relevance: 0.7,
                        source: source
                    ))
                }
            }
        }

        return memories
    }

    /// Extract regex matches from content
    private func extractMatches(content: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let range = NSRange(content.startIndex..., in: content)
        let matches = regex.matches(in: content, range: range)

        return matches.compactMap { match in
            guard match.numberOfRanges > 0 else { return nil }
            let range = match.range(at: 0)
            guard let swiftRange = Range(range, in: content) else { return nil }
            return String(content[swiftRange])
        }
    }

    // MARK: - Deduplication

    /// Deduplicate memories against existing store
    private func deduplicate(_ newMemories: [Memory]) async -> [Memory] {
        var deduplicated: [Memory] = []

        for newMemory in newMemories {
            // Check if similar memory already exists
            let existing = try? await store.searchFreetext(newMemory.content)

            var isDuplicate = false
            if let existingMemories = existing {
                for existingMemory in existingMemories {
                    // Simple similarity check: BM25 > 0.8 threshold
                    let similarity = calculateSimilarity(newMemory.content, existingMemory.content)
                    if similarity > 0.8 {
                        isDuplicate = true
                        // Update existing memory if new one has higher confidence
                        if newMemory.confidence > existingMemory.confidence {
                            var updated = existingMemory
                            updated.confidence = newMemory.confidence
                            updated.relevance = max(newMemory.relevance, existingMemory.relevance)
                            try? await store.update(updated)
                        }
                        break
                    }
                }
            }

            if !isDuplicate {
                deduplicated.append(newMemory)
            }
        }

        return deduplicated
    }

    /// Calculate simple word-based similarity (0-1)
    private func calculateSimilarity(_ text1: String, _ text2: String) -> Double {
        let words1 = Set(text1.lowercased().components(separatedBy: .whitespacesAndNewlines))
        let words2 = Set(text2.lowercased().components(separatedBy: .whitespacesAndNewlines))

        let intersection = words1.intersection(words2).count
        let union = words1.union(words2).count

        guard union > 0 else { return 0 }
        return Double(intersection) / Double(union)
    }

    // MARK: - Helper

    /// Create a memory record
    private func createMemory(
        category: MemoryCategory,
        content: String,
        confidence: Double,
        relevance: Double,
        source: String
    ) -> Memory {
        return Memory(
            category: category,
            content: content,
            confidence: confidence,
            relevance: relevance,
            source: source
        )
    }

    /// Execute operation with timeout
    private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw ExtractionError.timeout
            }

            guard let result = try await group.next() else {
                throw ExtractionError.timeout
            }

            group.cancelAll()
            return result
        }
    }
}

// MARK: - Errors

public enum ExtractionError: Error {
    case timeout
    case unsupportedCategory
    case invalidResponse
}
