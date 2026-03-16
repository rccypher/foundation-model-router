//
//  ModelTier.swift
//  Foundation Model Router
//
//  Core types for model tier classification and messaging.
//

import Foundation

// MARK: - Model Tier Enum

/// Model tier classification (1=on-device, 2=Haiku, 3=Sonnet, 4=Opus)
public enum ModelTier: Int, Sendable, Hashable, CaseIterable, CustomStringConvertible, Codable {
    case tier1 = 1
    case tier2 = 2
    case tier3 = 3
    case tier4 = 4

    public var description: String {
        switch self {
        case .tier1:
            return "Tier 1 (On-device)"
        case .tier2:
            return "Tier 2 (Haiku)"
        case .tier3:
            return "Tier 3 (Sonnet)"
        case .tier4:
            return "Tier 4 (Opus)"
        }
    }
}

// MARK: - Message Types

/// Message role in a conversation
public enum MessageRole: String, Sendable, Codable {
    case user
    case assistant
    case system
}

/// A single message in a conversation
public struct Message: Sendable, Equatable, Codable {
    public let role: MessageRole
    public let content: String

    public init(role: MessageRole, content: String) {
        self.role = role
        self.content = content
    }
}

// MARK: - Response Types

/// Streaming response chunk from a model provider
public enum ResponseChunk: Sendable {
    /// Text token from the model
    case token(String)

    /// Metadata about the response (usage, finish reason, etc.)
    case metadata(ResponseMetadata)

    /// Error occurred during streaming
    case error(Error)

    /// Stream completed successfully
    case done
}

/// Metadata about a completed or in-progress response
public struct ResponseMetadata: Sendable {
    public let inputTokens: Int
    public let outputTokens: Int
    public let finishReason: String?
    public let model: String?

    public init(
        inputTokens: Int,
        outputTokens: Int,
        finishReason: String? = nil,
        model: String? = nil
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.finishReason = finishReason
        self.model = model
    }
}

// MARK: - Provider Errors

/// Errors that can occur during provider operations
public enum ProviderError: Error, LocalizedError {
    case providerUnavailable(String)
    case missingCredentials(String)
    case invalidResponse
    case requestCancelled
    case rateLimitExceeded
    case contextLengthExceeded
    case apiError(statusCode: Int, message: String)
    case networkError(Error)
    case unknown(Error)

    public var errorDescription: String? {
        switch self {
        case .providerUnavailable(let provider):
            return "Provider '\(provider)' is not available on this system"
        case .missingCredentials(let provider):
            return "Missing API credentials for provider '\(provider)'"
        case .invalidResponse:
            return "Received invalid response from provider"
        case .requestCancelled:
            return "Request was cancelled"
        case .rateLimitExceeded:
            return "Rate limit exceeded"
        case .contextLengthExceeded:
            return "Context length exceeded for this model"
        case .apiError(let statusCode, let message):
            return "API error (\(statusCode)): \(message)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .unknown(let error):
            return "Unknown error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Configuration Error

/// Configuration-related errors
public enum ConfigurationError: Error, LocalizedError {
    case missingCredentials(String, tiers: [ModelTier])
    case invalidConfiguration(String)
    case keychainError(String)

    public var errorDescription: String? {
        switch self {
        case .missingCredentials(let provider, let tiers):
            let tierList = tiers.map { "\($0)" }.joined(separator: ", ")
            return "Missing credentials for \(provider) (required for: \(tierList))"
        case .invalidConfiguration(let message):
            return "Invalid configuration: \(message)"
        case .keychainError(let message):
            return "Keychain error: \(message)"
        }
    }
}
