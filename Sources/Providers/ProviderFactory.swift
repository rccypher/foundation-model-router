//
//  ProviderFactory.swift
//  Foundation Model Router
//
//  Core provider infrastructure and factory for tier-based model instantiation.
//

import Foundation
import Models

// MARK: - Model Provider Protocol

/// Protocol that all model providers must implement
public protocol ModelProvider: AnyObject, Sendable {
    /// The tier this provider serves
    var tier: ModelTier { get }

    /// The model identifier (e.g., "claude-sonnet-4-6")
    var modelIdentifier: String { get }

    /// Check if this provider is available on the current system
    func checkAvailability() async throws -> Bool

    /// Send a query to the model and stream the response
    func sendQuery(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error>

    /// Cancel all ongoing requests
    func cancelRequests() async
}

// MARK: - Provider Factory

/// Actor responsible for creating and managing model providers
public actor ProviderFactory {
    private let configuration: ModelConfiguration
    private var providerCache: [ModelTier: any ModelProvider] = [:]

    public init(configuration: ModelConfiguration) {
        self.configuration = configuration
    }

    /// Get a provider for the specified tier
    public func provider(for tier: ModelTier) async throws -> any ModelProvider {
        // Check cache first
        if let cached = providerCache[tier] {
            return cached
        }

        // Create new provider based on tier
        let provider: any ModelProvider

        switch tier {
        case .tier1:
            // On-device Foundation Models
            provider = try await createFoundationModelsProvider()

        case .tier2:
            // Claude Haiku
            provider = try await createAnthropicProvider(
                tier: .tier2,
                modelID: "claude-haiku-4-5-20251001"
            )

        case .tier3:
            // Claude Sonnet
            provider = try await createAnthropicProvider(
                tier: .tier3,
                modelID: "claude-sonnet-4-6"
            )

        case .tier4:
            // Claude Opus
            provider = try await createAnthropicProvider(
                tier: .tier4,
                modelID: "claude-opus-4-6"
            )
        }

        // Verify availability
        let isAvailable = try await provider.checkAvailability()
        if !isAvailable {
            throw ProviderError.providerUnavailable("\(tier)")
        }

        // Cache and return
        providerCache[tier] = provider
        return provider
    }

    /// Clear the provider cache
    public func clearCache() {
        providerCache.removeAll()
    }

    /// Get the fallback tier for a given tier (nil if no fallback available)
    public func fallbackTier(for tier: ModelTier) -> ModelTier? {
        switch tier {
        case .tier1:
            return .tier2
        case .tier2:
            return .tier3
        case .tier3:
            return .tier4
        case .tier4:
            return nil
        }
    }

    // MARK: - Private Factory Methods

    private func createAnthropicProvider(tier: ModelTier, modelID: String) async throws -> any ModelProvider {
        // Check if API key exists
        guard let apiKey = try configuration.getAnthropicAPIKey() else {
            throw ProviderError.missingCredentials("Anthropic")
        }

        return AnthropicProvider(
            tier: tier,
            modelIdentifier: modelID,
            apiKey: apiKey
        )
    }

    private func createFoundationModelsProvider() async throws -> any ModelProvider {
        // Foundation Models only available on macOS 15.0+
        if #available(macOS 15.0, *) {
            return FoundationModelsProvider(tier: .tier1)
        } else {
            throw ProviderError.providerUnavailable("Foundation Models require macOS 15.0 or later")
        }
    }
}
