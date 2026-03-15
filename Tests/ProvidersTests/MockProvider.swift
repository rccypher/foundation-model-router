//
//  MockProvider.swift
//  Foundation Model Router Tests
//
//  Mock provider implementation for testing.
//

import Foundation
@testable import FoundationModelRouter

// MARK: - Mock Provider

/// Mock provider for testing the provider abstraction layer
public final class MockProvider: ModelProvider, @unchecked Sendable {
    public let tier: ModelTier
    public let modelIdentifier: String

    // Mock configuration
    public var shouldFail: Bool = false
    public var failureError: Error = ProviderError.invalidResponse
    public var isAvailable: Bool = true
    public var simulatedDelay: TimeInterval = 0.0
    public var mockResponse: String = "Mock response"

    // Call tracking
    public private(set) var checkAvailabilityCalled = false
    public private(set) var sendQueryCalled = false
    public private(set) var cancelRequestsCalled = false
    public private(set) var lastMessages: [Message]?
    public private(set) var lastSystemPrompt: String?
    public private(set) var lastMaxTokens: Int?
    public private(set) var lastTemperature: Double?

    public init(tier: ModelTier, modelIdentifier: String = "mock-model") {
        self.tier = tier
        self.modelIdentifier = modelIdentifier
    }

    // MARK: - ModelProvider Protocol

    public func checkAvailability() async throws -> Bool {
        checkAvailabilityCalled = true
        if shouldFail {
            throw failureError
        }
        return isAvailable
    }

    public func sendQuery(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error> {
        sendQueryCalled = true
        lastMessages = messages
        lastSystemPrompt = systemPrompt
        lastMaxTokens = maxTokens
        lastTemperature = temperature

        return AsyncThrowingStream { continuation in
            Task {
                if self.shouldFail {
                    continuation.finish(throwing: self.failureError)
                    return
                }

                // Simulate delay
                if self.simulatedDelay > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(self.simulatedDelay * 1_000_000_000))
                }

                // Stream mock response word by word
                let words = self.mockResponse.components(separatedBy: " ")
                for word in words {
                    continuation.yield(.token(word + " "))
                }

                // Send metadata
                let metadata = ResponseMetadata(
                    inputTokens: messages.reduce(0) { $0 + $1.content.count / 4 },
                    outputTokens: words.count,
                    finishReason: "end_turn",
                    model: self.modelIdentifier
                )
                continuation.yield(.metadata(metadata))
                continuation.yield(.done)
                continuation.finish()
            }
        }
    }

    public func cancelRequests() async {
        cancelRequestsCalled = true
    }

    // MARK: - Test Helpers

    public func reset() {
        checkAvailabilityCalled = false
        sendQueryCalled = false
        cancelRequestsCalled = false
        lastMessages = nil
        lastSystemPrompt = nil
        lastMaxTokens = nil
        lastTemperature = nil
        shouldFail = false
        isAvailable = true
        simulatedDelay = 0.0
        mockResponse = "Mock response"
    }
}
