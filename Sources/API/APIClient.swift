//
//  APIClient.swift
//  Foundation Model Router
//
//  High-level API client for sending queries and managing providers.
//

import Foundation
import Models
import Providers

/// High-level API client for the Foundation Model Router
public actor APIClient {
    private let configuration: ModelConfiguration
    private let factory: ProviderFactory

    public init(configuration: ModelConfiguration) {
        self.configuration = configuration
        self.factory = ProviderFactory(configuration: configuration)
    }

    // MARK: - Query Methods

    /// Send a query to a specific tier and stream the response
    public func sendQuery(
        messages: [Message],
        tier: ModelTier,
        systemPrompt: String? = nil,
        maxTokens: Int? = nil,
        temperature: Double? = nil
    ) async throws -> (stream: AsyncThrowingStream<ResponseChunk, Error>, tier: ModelTier) {
        // Get configuration defaults
        let actualMaxTokens: Int
        if let maxTokens = maxTokens {
            actualMaxTokens = maxTokens
        } else {
            actualMaxTokens = await configuration.getDefaultMaxTokens()
        }

        let actualTemperature: Double
        if let temperature = temperature {
            actualTemperature = temperature
        } else {
            actualTemperature = await configuration.getDefaultTemperature()
        }

        // Check if tier is enabled
        guard await configuration.isTierEnabled(tier) else {
            throw ProviderError.providerUnavailable("Tier \(tier) is disabled")
        }

        // Check context window
        guard TokenCounter.fitsInContext(
            messages: messages,
            tier: tier,
            systemPrompt: systemPrompt,
            maxOutputTokens: actualMaxTokens
        ) else {
            throw ProviderError.contextLengthExceeded
        }

        // Get provider for tier
        let provider = try await factory.provider(for: tier)

        // Send query
        let stream = try await provider.sendQuery(
            messages: messages,
            systemPrompt: systemPrompt,
            maxTokens: actualMaxTokens,
            temperature: actualTemperature
        )

        return (stream, tier)
    }

    /// Send a simple query with automatic tier selection
    public func sendSimpleQuery(
        prompt: String,
        tier: ModelTier = .tier2,
        systemPrompt: String? = nil
    ) async throws -> (stream: AsyncThrowingStream<ResponseChunk, Error>, tier: ModelTier) {
        let messages = [Message(role: .user, content: prompt)]

        return try await sendQuery(
            messages: messages,
            tier: tier,
            systemPrompt: systemPrompt
        )
    }

    /// Send a query with automatic fallback on failure
    public func sendQueryWithFallback(
        messages: [Message],
        tier: ModelTier,
        systemPrompt: String? = nil,
        maxTokens: Int? = nil,
        temperature: Double? = nil
    ) async throws -> (stream: AsyncThrowingStream<ResponseChunk, Error>, tier: ModelTier) {
        var currentTier = tier
        let maxAttempts = await configuration.getMaxFallbackAttempts()

        for _ in 0...maxAttempts {
            do {
                return try await sendQuery(
                    messages: messages,
                    tier: currentTier,
                    systemPrompt: systemPrompt,
                    maxTokens: maxTokens,
                    temperature: temperature
                )
            } catch {
                // Only fallback on certain errors
                if shouldFallback(error: error), let fallback = await factory.fallbackTier(for: currentTier) {
                    currentTier = fallback
                    continue
                } else {
                    throw error
                }
            }
        }

        throw ProviderError.providerUnavailable("All fallback attempts exhausted")
    }

    // MARK: - Utility Methods

    /// Collect a complete response from a stream
    public static func collectResponse(
        from stream: AsyncThrowingStream<ResponseChunk, Error>
    ) async throws -> (text: String, metadata: ResponseMetadata?) {
        var text = ""
        var metadata: ResponseMetadata?

        for try await chunk in stream {
            switch chunk {
            case .token(let token):
                text += token
            case .metadata(let meta):
                metadata = meta
            case .error(let error):
                throw error
            case .done:
                break
            }
        }

        return (text, metadata)
    }

    /// Get available tiers based on current configuration
    public func getAvailableTiers() async -> [ModelTier] {
        var available: [ModelTier] = []

        for tier in ModelTier.allCases {
            guard await configuration.isTierEnabled(tier) else {
                continue
            }

            do {
                let provider = try await factory.provider(for: tier)
                if try await provider.checkAvailability() {
                    available.append(tier)
                }
            } catch {
                // Provider not available
                continue
            }
        }

        return available
    }

    /// Cancel all ongoing requests
    public func cancelAllRequests() async {
        // This would need to be implemented by tracking active providers
        // For now, we'll clear the cache which will release provider references
        await factory.clearCache()
    }

    /// Clear provider cache (useful for testing or credential updates)
    public func clearProviderCache() async {
        await factory.clearCache()
    }

    // MARK: - Private Helpers

    private func shouldFallback(error: Error) -> Bool {
        guard let providerError = error as? ProviderError else {
            return false
        }

        switch providerError {
        case .providerUnavailable, .missingCredentials, .contextLengthExceeded:
            return true
        case .rateLimitExceeded:
            return true
        default:
            return false
        }
    }
}
