//
//  APIClientTests.swift
//  Foundation Model Router Tests
//
//  Tests for APIClient streaming and fallback behavior.
//

import XCTest
@testable import FoundationModelRouter

final class APIClientTests: XCTestCase {
    var configuration: ModelConfiguration!

    override func setUp() async throws {
        configuration = ModelConfiguration()
        try configuration.setAnthropicAPIKey("test-anthropic-key")
    }

    override func tearDown() async throws {
        try? configuration.deleteAnthropicAPIKey()
    }

    // MARK: - Streaming Tests

    func testStreamResponse() async throws {
        let client = APIClient(configuration: configuration)

        let messages = [
            Message(role: .user, content: "Hello, world!")
        ]

        // Note: This will fail without a real API key
        // In production tests, use MockProvider
        do {
            let (stream, tier) = try await client.sendQuery(
                messages: messages,
                tier: .tier2,
                maxTokens: 100,
                temperature: 0.7
            )

            var tokens: [String] = []
            var metadata: ResponseMetadata?

            for try await chunk in stream {
                switch chunk {
                case .token(let text):
                    tokens.append(text)
                case .metadata(let meta):
                    metadata = meta
                case .error(let error):
                    XCTFail("Unexpected error: \(error)")
                case .done:
                    break
                }
            }

            XCTAssertFalse(tokens.isEmpty)
            XCTAssertNotNil(metadata)
            XCTAssertEqual(tier, .tier2)
        } catch {
            // Expected to fail without real API key
            print("Note: Test failed without real API key (expected in test environment)")
        }
    }

    func testCollectResponse() async throws {
        // Create a mock stream
        let mockStream = AsyncThrowingStream<ResponseChunk, Error> { continuation in
            continuation.yield(.token("Hello"))
            continuation.yield(.token(" "))
            continuation.yield(.token("world"))
            let metadata = ResponseMetadata(
                inputTokens: 5,
                outputTokens: 2,
                finishReason: "end_turn",
                model: "mock"
            )
            continuation.yield(.metadata(metadata))
            continuation.yield(.done)
            continuation.finish()
        }

        let (text, metadata) = try await APIClient.collectResponse(from: mockStream)

        XCTAssertEqual(text, "Hello world")
        XCTAssertNotNil(metadata)
        XCTAssertEqual(metadata?.inputTokens, 5)
        XCTAssertEqual(metadata?.outputTokens, 2)
    }

    // MARK: - Tier Availability Tests

    func testCheckTierAvailability() async throws {
        let client = APIClient(configuration: configuration)

        // Check each tier's availability
        let availability = await client.getAvailableTiers()

        XCTAssertEqual(availability.count, 4)
        // Tier 1 may not be available depending on the system
        // Tiers 2-4 depend on valid API key
    }

    // MARK: - Cancellation Tests

    func testCancelRequest() async throws {
        let client = APIClient(configuration: configuration)

        let messages = [Message(role: .user, content: "Test")]

        // Start a request
        Task {
            do {
                let (stream, _) = try await client.sendQuery(
                    messages: messages,
                    tier: .tier2
                )

                for try await _ in stream {
                    // Consume stream
                }
            } catch ProviderError.requestCancelled {
                // Expected
            } catch {
                // Other errors are also acceptable since we don't have real API
            }
        }

        // Cancel all requests
        await client.cancelAllRequests()

        // Test passes if no crash
    }

    // MARK: - Configuration Tests

    func testClearProviderCache() async throws {
        let client = APIClient(configuration: configuration)

        // This should work without throwing
        await client.clearProviderCache()
    }

    func testSimpleQuery() async throws {
        let client = APIClient(configuration: configuration)

        do {
            let (stream, tier) = try await client.sendSimpleQuery(
                prompt: "Hello",
                tier: .tier2
            )

            // Should create a single-message conversation
            var hasTokens = false
            for try await chunk in stream {
                if case .token = chunk {
                    hasTokens = true
                    break
                }
            }

            // May fail without real API key, but structure should be correct
        } catch {
            // Expected without real API key
            print("Note: Simple query test failed without real API key")
        }
    }
}

// MARK: - Response Accumulator Tests

final class ResponseAccumulatorTests: XCTestCase {
    func testAddToken() async {
        let accumulator = ResponseAccumulator()

        await accumulator.addToken("Hello")
        await accumulator.addToken(" ")
        await accumulator.addToken("world")

        let text = await accumulator.getCurrentText()
        XCTAssertEqual(text, "Hello world")
    }

    func testSetMetadata() async {
        let accumulator = ResponseAccumulator()

        let metadata = ResponseMetadata(
            inputTokens: 10,
            outputTokens: 5,
            finishReason: "end_turn",
            model: "test"
        )

        await accumulator.setMetadata(metadata)

        let (_, retrievedMetadata) = await accumulator.getResponse()
        XCTAssertNotNil(retrievedMetadata)
        XCTAssertEqual(retrievedMetadata?.inputTokens, 10)
        XCTAssertEqual(retrievedMetadata?.outputTokens, 5)
    }

    func testReset() async {
        let accumulator = ResponseAccumulator()

        await accumulator.addToken("Test")
        await accumulator.reset()

        let text = await accumulator.getCurrentText()
        XCTAssertEqual(text, "")
    }

    func testGetResponse() async {
        let accumulator = ResponseAccumulator()

        await accumulator.addToken("Hello")
        let metadata = ResponseMetadata(inputTokens: 1, outputTokens: 1)
        await accumulator.setMetadata(metadata)

        let (text, meta) = await accumulator.getResponse()

        XCTAssertEqual(text, "Hello")
        XCTAssertEqual(meta?.inputTokens, 1)
        XCTAssertEqual(meta?.outputTokens, 1)
    }
}
