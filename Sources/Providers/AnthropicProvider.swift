//
//  AnthropicProvider.swift
//  Foundation Model Router
//
//  Anthropic API client for Claude models with streaming support.
//

import Foundation
import Models

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Provider implementation for Anthropic's Claude models
public final class AnthropicProvider: ModelProvider, @unchecked Sendable {
    public let tier: ModelTier
    public let modelIdentifier: String

    private let apiKey: String
    private let baseURL = "https://api.anthropic.com/v1"
    private let apiVersion = "2023-06-01"

    private var activeTasks: Set<UUID> = []
    private let lock = NSLock()

    public init(tier: ModelTier, modelIdentifier: String, apiKey: String) {
        self.tier = tier
        self.modelIdentifier = modelIdentifier
        self.apiKey = apiKey
    }

    // MARK: - ModelProvider Protocol

    public func checkAvailability() async throws -> Bool {
        // Simple check: verify we have a valid-looking API key
        guard !apiKey.isEmpty, apiKey.hasPrefix("sk-ant-") else {
            return false
        }
        return true
    }

    public func sendQuery(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error> {
        let taskID = UUID()

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    // Register task
                    self.registerTask(taskID)
                    defer { self.unregisterTask(taskID) }

                    // Build request
                    let request = try self.buildRequest(
                        messages: messages,
                        systemPrompt: systemPrompt,
                        maxTokens: maxTokens,
                        temperature: temperature
                    )

                    // Execute streaming request
                    try await self.executeStreamingRequest(request, continuation: continuation)

                } catch {
                    continuation.yield(.error(error))
                    continuation.finish(throwing: error)
                }
            }
        }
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

    private func buildRequest(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) throws -> URLRequest {
        guard let url = URL(string: "\(baseURL)/messages") else {
            throw ProviderError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")

        // Build message array (filter out system messages - they go in system parameter)
        let apiMessages = messages
            .filter { $0.role != .system }
            .map { message in
                [
                    "role": message.role.rawValue,
                    "content": message.content
                ] as [String: Any]
            }

        // Build request body
        var body: [String: Any] = [
            "model": modelIdentifier,
            "messages": apiMessages,
            "max_tokens": maxTokens,
            "temperature": temperature,
            "stream": true
        ]

        // Add system prompt if provided
        if let systemPrompt = systemPrompt {
            body["system"] = systemPrompt
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return request
    }

    private func executeStreamingRequest(
        _ request: URLRequest,
        continuation: AsyncThrowingStream<ResponseChunk, Error>.Continuation
    ) async throws {
        // Create URLSession with streaming configuration
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300 // 5 minutes
        config.timeoutIntervalForResource = 600 // 10 minutes
        let session = URLSession(configuration: config)

        // Execute request
        let (asyncBytes, response) = try await session.bytes(for: request)

        // Check HTTP response
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            // Try to read error message
            var errorMessage = "HTTP \(httpResponse.statusCode)"
            for try await line in asyncBytes.lines {
                errorMessage = line
                break
            }
            throw ProviderError.apiError(statusCode: httpResponse.statusCode, message: errorMessage)
        }

        // Parse SSE stream
        var currentText = ""
        var inputTokens = 0
        var outputTokens = 0

        for try await line in asyncBytes.lines {
            // Check if task was cancelled
            lock.lock()
            let isCancelled = !activeTasks.contains(where: { _ in true })
            lock.unlock()

            if isCancelled {
                continuation.yield(.error(ProviderError.requestCancelled))
                continuation.finish(throwing: ProviderError.requestCancelled)
                return
            }

            // Skip empty lines and comments
            guard !line.isEmpty, !line.hasPrefix(":") else {
                continue
            }

            // Parse SSE format: "event: message_start", "data: {...}"
            if line.hasPrefix("data: ") {
                let jsonString = String(line.dropFirst(6)) // Remove "data: "

                guard let jsonData = jsonString.data(using: .utf8) else {
                    continue
                }

                do {
                    guard let json = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
                        continue
                    }

                    let eventType = json["type"] as? String

                    switch eventType {
                    case "content_block_start":
                        // Starting a new content block
                        break

                    case "content_block_delta":
                        // New text delta
                        if let delta = json["delta"] as? [String: Any],
                           let text = delta["text"] as? String {
                            currentText += text
                            continuation.yield(.token(text))
                        }

                    case "message_delta":
                        // Usage information
                        if let usage = json["usage"] as? [String: Any] {
                            outputTokens = usage["output_tokens"] as? Int ?? outputTokens
                        }

                    case "message_start":
                        // Message metadata
                        if let message = json["message"] as? [String: Any],
                           let usage = message["usage"] as? [String: Any] {
                            inputTokens = usage["input_tokens"] as? Int ?? 0
                        }

                    case "message_stop":
                        // Stream complete
                        let metadata = ResponseMetadata(
                            inputTokens: inputTokens,
                            outputTokens: outputTokens,
                            finishReason: "end_turn",
                            model: modelIdentifier
                        )
                        continuation.yield(.metadata(metadata))
                        continuation.yield(.done)

                    default:
                        // Unknown event type, ignore
                        break
                    }
                } catch {
                    // JSON parsing error, skip this line
                    continue
                }
            }
        }

        continuation.finish()
    }
}

// MARK: - Retry Logic Extension

extension AnthropicProvider {
    /// Send query with automatic retry on transient errors
    public func sendQueryWithRetry(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double,
        maxRetries: Int = 3
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error> {
        var lastError: Error?

        for attempt in 0..<maxRetries {
            do {
                return try await sendQuery(
                    messages: messages,
                    systemPrompt: systemPrompt,
                    maxTokens: maxTokens,
                    temperature: temperature
                )
            } catch let error as ProviderError {
                lastError = error

                // Only retry on network errors or rate limits
                switch error {
                case .networkError, .rateLimitExceeded:
                    if attempt < maxRetries - 1 {
                        // Exponential backoff
                        let delaySeconds = pow(2.0, Double(attempt))
                        try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
                        continue
                    }
                default:
                    throw error
                }
            } catch {
                throw error
            }
        }

        throw lastError ?? ProviderError.unknown(NSError(domain: "AnthropicProvider", code: -1))
    }
}
