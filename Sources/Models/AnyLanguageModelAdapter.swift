import Foundation

/// Adapter for AnyLanguageModel package integration
/// Wraps github.com/mattt/AnyLanguageModel backends
/// PLACEHOLDER: Full implementation requires AnyLanguageModel package dependency
///
/// Each tier maps to an AnyLanguageModel backend:
/// - Tier 1 → FoundationModelsBackend (on-device)
/// - Tier 2 → AnthropicBackend(model: "claude-haiku-4-5-20251001")
/// - Tier 3 → AnthropicBackend(model: "claude-sonnet-4-6")
/// - Tier 4 → AnthropicBackend(model: "claude-opus-4-6")
public protocol AnyLanguageModelAdapter {

    /// Execute a query with streaming response
    ///
    /// - Parameters:
    ///   - query: User query with optional context
    ///   - onChunk: Callback for each streaming token chunk
    ///   - onComplete: Callback when generation completes
    ///   - onError: Callback for errors
    func executeQuery(
        query: String,
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (QueryResult) -> Void,
        onError: @escaping (Error) -> Void
    ) async throws

    /// Cancel in-flight query (FR-009)
    func cancel() async
}

/// Result of query execution
public struct QueryResult: Sendable {
    /// Complete response text
    public let responseText: String

    /// Total tokens used (input + output)
    public let tokensUsed: Int

    /// Generation latency in milliseconds
    public let latencyMs: Int

    /// Model that generated the response
    public let modelID: String

    public init(
        responseText: String,
        tokensUsed: Int,
        latencyMs: Int,
        modelID: String
    ) {
        self.responseText = responseText
        self.tokensUsed = tokensUsed
        self.latencyMs = latencyMs
        self.modelID = modelID
    }
}

// MARK: - Placeholder Implementations

/// Placeholder adapter for Apple Foundation Models (Tier 1)
/// PLACEHOLDER: Requires AnyLanguageModel.FoundationModelsBackend
public struct FoundationModelsAdapter: AnyLanguageModelAdapter {

    public init() {}

    public func executeQuery(
        query: String,
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (QueryResult) -> Void,
        onError: @escaping (Error) -> Void
    ) async throws {
        // PLACEHOLDER: Will integrate FoundationModelsBackend
        throw AdapterError.notImplemented("FoundationModelsBackend integration pending")
    }

    public func cancel() async {
        // PLACEHOLDER: Cancel implementation
    }
}

/// Placeholder adapter for Anthropic models (Tiers 2-4)
/// PLACEHOLDER: Requires AnyLanguageModel.AnthropicBackend
public struct AnthropicAdapter: AnyLanguageModelAdapter {

    private let modelID: String

    public init(modelID: String) {
        self.modelID = modelID
    }

    public func executeQuery(
        query: String,
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (QueryResult) -> Void,
        onError: @escaping (Error) -> Void
    ) async throws {
        // PLACEHOLDER: Will integrate AnthropicBackend
        throw AdapterError.notImplemented("AnthropicBackend integration pending")
    }

    public func cancel() async {
        // PLACEHOLDER: Cancel implementation
    }
}

// MARK: - Errors

public enum AdapterError: Error, LocalizedError {
    case notImplemented(String)
    case modelUnavailable(String)
    case networkError(Error)
    case rateLimitExceeded
    case authenticationFailed

    public var errorDescription: String? {
        switch self {
        case .notImplemented(let message):
            return "Not implemented: \(message)"
        case .modelUnavailable(let model):
            return "Model unavailable: \(model)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .rateLimitExceeded:
            return "Rate limit exceeded"
        case .authenticationFailed:
            return "Authentication failed - check API key"
        }
    }
}
