//
//  ResponseStreamer.swift
//  Foundation Model Router
//
//  SwiftUI-compatible observable object for streaming response display.
//

import Foundation
import SwiftUI
import Combine
import Models

/// Observable object for streaming responses in SwiftUI views
@MainActor
public class ResponseStreamer: ObservableObject {
    // MARK: - Published Properties

    /// Current accumulated text from the stream
    @Published public private(set) var currentText: String = ""

    /// Streaming state
    @Published public private(set) var isStreaming: Bool = false

    /// Error state
    @Published public private(set) var error: Error?

    /// Response metadata (available after completion)
    @Published public private(set) var metadata: ResponseMetadata?

    /// Progress information
    @Published public private(set) var tokensReceived: Int = 0

    // MARK: - Initialization

    public init() {}

    // MARK: - Streaming Control

    /// Start streaming from a response chunk stream
    public func startStreaming<S: AsyncSequence>(
        from stream: S
    ) async where S.Element == ResponseChunk {
        reset()
        isStreaming = true
        error = nil

        do {
            for try await chunk in stream {
                processChunk(chunk)

                // Exit on completion
                if case .done = chunk {
                    break
                }
            }

            isStreaming = false
        } catch {
            self.error = error
            isStreaming = false
        }
    }

    /// Process a single response chunk
    private func processChunk(_ chunk: ResponseChunk) {
        switch chunk {
        case .token(let text):
            currentText += text
            tokensReceived += 1

        case .metadata(let meta):
            metadata = meta

        case .error(let err):
            error = err

        case .done:
            isStreaming = false
        }
    }

    /// Cancel the current stream
    public func cancel() {
        isStreaming = false
    }

    /// Reset the streamer state
    public func reset() {
        currentText = ""
        isStreaming = false
        error = nil
        metadata = nil
        tokensReceived = 0
    }

    // MARK: - Computed Properties

    /// Whether an error occurred
    public var hasError: Bool {
        return error != nil
    }

    /// Whether the response is complete
    public var isComplete: Bool {
        return !isStreaming && metadata != nil
    }

    /// Estimated completion percentage (based on token count)
    public func estimatedProgress(maxTokens: Int) -> Double {
        guard tokensReceived > 0 else { return 0.0 }
        return min(1.0, Double(tokensReceived) / Double(maxTokens))
    }
}

// MARK: - Response Accumulator (for non-SwiftUI contexts)

/// Thread-safe accumulator for streaming responses
public actor ResponseAccumulator {
    private var text: String = ""
    private var metadata: ResponseMetadata?

    public init() {}

    /// Add a token to the accumulated text
    public func addToken(_ token: String) {
        text += token
    }

    /// Set the response metadata
    public func setMetadata(_ metadata: ResponseMetadata) {
        self.metadata = metadata
    }

    /// Get the current accumulated text
    public func getCurrentText() -> String {
        return text
    }

    /// Get the complete response
    public func getResponse() -> (text: String, metadata: ResponseMetadata?) {
        return (text, metadata)
    }

    /// Reset the accumulator
    public func reset() {
        text = ""
        metadata = nil
    }
}

// MARK: - Progress Update

/// Progress update for UI binding
public struct StreamProgress: Sendable {
    public let tokensReceived: Int
    public let estimatedCompletion: Double
    public let isComplete: Bool

    public init(tokensReceived: Int, estimatedCompletion: Double, isComplete: Bool) {
        self.tokensReceived = tokensReceived
        self.estimatedCompletion = estimatedCompletion
        self.isComplete = isComplete
    }
}

// MARK: - SwiftUI View Extensions

#if canImport(SwiftUI)
extension View {
    /// Modifier to observe streaming progress
    public func onStreamingProgress(
        _ streamer: ResponseStreamer,
        perform action: @escaping (StreamProgress) -> Void
    ) -> some View {
        self.onChange(of: streamer.tokensReceived) { oldValue, newValue in
            let progress = StreamProgress(
                tokensReceived: newValue,
                estimatedCompletion: streamer.estimatedProgress(maxTokens: 4096),
                isComplete: streamer.isComplete
            )
            action(progress)
        }
    }
}
#endif
