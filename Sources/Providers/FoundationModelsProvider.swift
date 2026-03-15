//
//  FoundationModelsProvider.swift
//  Foundation Model Router
//
//  On-device Apple Intelligence provider for Tier 1 (macOS 15.0+).
//

import Foundation
import Models

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Provider for Apple's on-device Foundation Models (Tier 1)
@available(macOS 15.0, *)
public final class FoundationModelsProvider: ModelProvider, @unchecked Sendable {
    public let tier: ModelTier
    public let modelIdentifier: String

    private var activeTasks: Set<UUID> = []
    private let lock = NSLock()

    public init(tier: ModelTier, modelIdentifier: String = "foundation-model-on-device") {
        self.tier = tier
        self.modelIdentifier = modelIdentifier
    }

    // MARK: - ModelProvider Protocol

    public func checkAvailability() async throws -> Bool {
        #if canImport(FoundationModels)
        // Check if Foundation Models are available on this system
        // This would use the actual API when available
        // For now, we return a conservative check based on OS version
        if #available(macOS 15.0, *) {
            return true
        }
        return false
        #else
        // Foundation Models not available at compile time
        return false
        #endif
    }

    public func sendQuery(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error> {
        #if canImport(FoundationModels)
        let taskID = UUID()

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    // Register task
                    self.registerTask(taskID)
                    defer { self.unregisterTask(taskID) }

                    // Build the prompt from messages
                    let prompt = self.buildPrompt(messages: messages, systemPrompt: systemPrompt)

                    // PLACEHOLDER: This is where we would use the @Generable macro
                    // and the actual Foundation Models API
                    //
                    // Example (when API is available):
                    // let model = FoundationLanguageModel()
                    // let stream = try await model.generate(
                    //     prompt: prompt,
                    //     maxTokens: maxTokens,
                    //     temperature: temperature
                    // )
                    //
                    // for try await token in stream {
                    //     continuation.yield(.token(token))
                    // }

                    // For now, provide a fallback that indicates unavailability
                    throw ProviderError.providerUnavailable("Foundation Models API not yet available. Please use Tier 2+ or wait for macOS 15 release.")

                } catch {
                    continuation.yield(.error(error))
                    continuation.finish(throwing: error)
                }
            }
        }
        #else
        // Foundation Models not available
        return AsyncThrowingStream { continuation in
            continuation.yield(.error(ProviderError.providerUnavailable("Foundation Models require macOS 15.0 or later")))
            continuation.finish(throwing: ProviderError.providerUnavailable("Foundation Models require macOS 15.0 or later"))
        }
        #endif
    }

    public func cancelRequests() async {
        lock.lock()
        activeTasks.removeAll()
        lock.unlock()
    }

    // MARK: - Private Methods

    private func registerTask(_ id: UUID) {
        lock.lock()
        activeTasks.insert(id)
        lock.unlock()
    }

    private func unregisterTask(_ id: UUID) {
        lock.lock()
        activeTasks.remove(id)
        lock.unlock()
    }

    private func buildPrompt(messages: [Message], systemPrompt: String?) -> String {
        var prompt = ""

        // Add system prompt if provided
        if let systemPrompt = systemPrompt {
            prompt += "System: \(systemPrompt)\n\n"
        }

        // Add conversation history
        for message in messages {
            let role = message.role == .user ? "User" : "Assistant"
            prompt += "\(role): \(message.content)\n\n"
        }

        // Add final prompt for assistant response
        prompt += "Assistant:"

        return prompt
    }
}

// MARK: - Graceful Degradation

@available(macOS 15.0, *)
extension FoundationModelsProvider {
    /// Check if the system supports on-device inference
    public static func isSupported() -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 15.0, *) {
            // Additional checks could be added here:
            // - Check for required hardware (Apple Silicon)
            // - Check for available memory
            // - Check for model download status
            return true
        }
        return false
        #else
        return false
        #endif
    }

    /// Get the fallback tier when Foundation Models are unavailable
    public static var fallbackTier: ModelTier {
        return .tier2
    }
}

// MARK: - Placeholder for Future Integration

/*
 When the Foundation Models API becomes available, integrate as follows:

 1. Import the actual FoundationModels framework
 2. Use the @Generable macro to access on-device models
 3. Implement streaming using the framework's AsyncSequence
 4. Handle model download and caching

 Example integration:

 ```swift
 import FoundationModels

 @available(macOS 15.0, *)
 public final class FoundationModelsProvider: ModelProvider {
     @Generable
     private var model: FoundationLanguageModel

     public func sendQuery(...) async throws -> AsyncThrowingStream<ResponseChunk, Error> {
         return AsyncThrowingStream { continuation in
             Task {
                 do {
                     for try await token in model.generate(prompt: prompt) {
                         continuation.yield(.token(token))
                     }

                     let metadata = ResponseMetadata(
                         inputTokens: estimateTokens(prompt),
                         outputTokens: estimateTokens(generatedText),
                         finishReason: "end_turn",
                         model: modelIdentifier
                     )
                     continuation.yield(.metadata(metadata))
                     continuation.yield(.done)
                     continuation.finish()
                 } catch {
                     continuation.yield(.error(error))
                     continuation.finish(throwing: error)
                 }
             }
         }
     }
 }
 ```
 */
