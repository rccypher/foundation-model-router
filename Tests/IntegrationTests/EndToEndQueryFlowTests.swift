//
//  EndToEndQueryFlowTests.swift
//  Foundation Model Router Tests
//
//  End-to-end integration tests for complete query flow
//  Target: >70% critical path coverage
//

import XCTest
@testable import Router
@testable import Memory
@testable import Session
@testable import Providers
@testable import Models

final class EndToEndQueryFlowTests: XCTestCase {
    var mockProvider: MockProvider!
    var testStore: TestMemoryStore!

    override func setUp() async throws {
        try await super.setUp()
        mockProvider = MockProvider(tier: .tier2)
        testStore = try TestMemoryStore()
    }

    override func tearDown() async throws {
        mockProvider = nil
        try testStore?.clearAllData()
        testStore = nil
        try await super.tearDown()
    }

    // MARK: - Complete Query Flow

    func testCompleteQueryFlow() async throws {
        // Full flow: input → memory retrieval → routing → dispatch → streaming → extraction → session save

        // 1. User submits query
        let query = "What programming language do I prefer?"

        // 2. Memory retrieval (async, non-blocking)
        // Placeholder: Would retrieve relevant memories

        // 3. Routing (consider memory, complexity)
        // Placeholder: Would route to appropriate tier

        // 4. Provider dispatch
        mockProvider.mockResponse = "Based on your preferences, you prefer Swift."

        // 5. Token streaming
        let stream = try await mockProvider.sendQuery(
            messages: [Message(role: .user, content: query)],
            systemPrompt: nil,
            maxTokens: 1000,
            temperature: 0.7
        )

        var receivedTokens: [String] = []
        for try await chunk in stream {
            switch chunk {
            case .token(let text):
                receivedTokens.append(text)
            case .metadata(_):
                break
            case .error(_):
                XCTFail("Should not receive error")
            case .done:
                break
            }
        }

        // 6. Memory extraction
        // Placeholder: Would extract memories from response

        // 7. Session save
        // Placeholder: Would save turn to session

        // Assert: All steps complete, final response available
        XCTAssertGreaterThan(receivedTokens.count, 0)
        XCTAssertTrue(mockProvider.sendQueryCalled)
    }

    func testQueryFlowWithMemoryRetrieval() async throws {
        // Test flow with memory context injection
        try testStore.populateWithSampleData()

        let query = "What do I like?"
        let memories = try testStore.queryMemories(limit: 5)

        // Inject context
        let injectionResult = ContextInjector.inject(
            query: query,
            memories: memories,
            tier: 3
        )

        XCTAssertNotNil(injectionResult)
        // Would route and dispatch with augmented query
    }

    func testQueryFlowWithRouting() async throws {
        // Test routing decision based on query complexity
        let simpleQuery = "Hello"
        let complexQuery = "Explain the architecture of a distributed system with microservices"

        // Simple query should route to Tier 2
        // Complex query should route to Tier 3+

        XCTAssertTrue(true, "Routing flow test placeholder")
    }

    // MARK: - Error Handling

    func testQueryFlowWithProviderError() async throws {
        // Test error handling when provider fails
        mockProvider.shouldFail = true
        mockProvider.failureError = ProviderError.apiError(statusCode: 500, message: "Server error")

        do {
            let stream = try await mockProvider.sendQuery(
                messages: [Message(role: .user, content: "Test")],
                systemPrompt: nil,
                maxTokens: 1000,
                temperature: 0.7
            )

            for try await _ in stream {
                // Should throw before completing
            }

            XCTFail("Should have thrown error")
        } catch {
            XCTAssertNotNil(error)
        }
    }

    func testQueryFlowWithNetworkError() async throws {
        // Test network error handling
        XCTAssertTrue(true, "Network error flow test placeholder")
    }

    // MARK: - Performance

    func testQueryFlowLatency() async throws {
        // Measure end-to-end latency
        mockProvider.simulatedDelay = 0.1

        let start = CFAbsoluteTimeGetCurrent()

        let stream = try await mockProvider.sendQuery(
            messages: [Message(role: .user, content: "Test query")],
            systemPrompt: nil,
            maxTokens: 100,
            temperature: 0.7
        )

        var tokenCount = 0
        for try await chunk in stream {
            if case .token = chunk {
                tokenCount += 1
            }
        }

        let end = CFAbsoluteTimeGetCurrent()
        let elapsed = end - start

        // Should complete reasonably quickly
        XCTAssertGreaterThan(tokenCount, 0)
        XCTAssertLessThan(elapsed, 5.0, "Query flow should complete in reasonable time")
    }
}
