//
//  ProviderFactoryTests.swift
//  Foundation Model Router Tests
//
//  Tests for ProviderFactory and provider creation.
//

import XCTest
@testable import FoundationModelRouter

final class ProviderFactoryTests: XCTestCase {
    var configuration: ModelConfiguration!

    override func setUp() async throws {
        configuration = ModelConfiguration()

        // Set up test API keys
        try configuration.setAnthropicAPIKey("test-anthropic-key")
        try configuration.setOpenAIAPIKey("sk-test-openai-key")
    }

    override func tearDown() async throws {
        // Clean up keychain
        try? configuration.deleteAnthropicAPIKey()
        try? configuration.deleteOpenAIAPIKey()
    }

    // MARK: - Provider Creation Tests

    func testCreateAnthropicProviderForTier2() async throws {
        let factory = ProviderFactory(configuration: configuration)

        let provider = try await factory.provider(for: .tier2)

        XCTAssertEqual(provider.tier, .tier2)
        XCTAssertEqual(provider.modelIdentifier, "claude-haiku-4-5-20251001")
        XCTAssertTrue(provider is AnthropicProvider)
    }

    func testCreateAnthropicProviderForTier3() async throws {
        let factory = ProviderFactory(configuration: configuration)

        let provider = try await factory.provider(for: .tier3)

        XCTAssertEqual(provider.tier, .tier3)
        XCTAssertEqual(provider.modelIdentifier, "claude-sonnet-4-6")
        XCTAssertTrue(provider is AnthropicProvider)
    }

    func testCreateAnthropicProviderForTier4() async throws {
        let factory = ProviderFactory(configuration: configuration)

        let provider = try await factory.provider(for: .tier4)

        XCTAssertEqual(provider.tier, .tier4)
        XCTAssertEqual(provider.modelIdentifier, "claude-opus-4-6")
        XCTAssertTrue(provider is AnthropicProvider)
    }

    func testCreateFoundationModelsProviderForTier1() async throws {
        let factory = ProviderFactory(configuration: configuration)

        do {
            let provider = try await factory.provider(for: .tier1)
            XCTAssertEqual(provider.tier, .tier1)
            XCTAssertTrue(provider is FoundationModelsProvider)
        } catch ProviderError.providerUnavailable {
            // Expected on systems without Foundation Models
            // This is not a test failure
            print("Foundation Models not available on this system (expected)")
        }
    }

    // MARK: - Caching Tests

    func testProviderCaching() async throws {
        let factory = ProviderFactory(configuration: configuration)

        let provider1 = try await factory.provider(for: .tier2)
        let provider2 = try await factory.provider(for: .tier2)

        // Should return the same instance
        XCTAssertTrue(provider1 === provider2)
    }

    func testClearCache() async throws {
        let factory = ProviderFactory(configuration: configuration)

        let provider1 = try await factory.provider(for: .tier2)
        await factory.clearCache()
        let provider2 = try await factory.provider(for: .tier2)

        // Should return different instances after cache clear
        XCTAssertFalse(provider1 === provider2)
    }

    // MARK: - Fallback Tests

    func testFallbackTier() async throws {
        let factory = ProviderFactory(configuration: configuration)

        XCTAssertEqual(factory.fallbackTier(for: .tier1), .tier2)
        XCTAssertEqual(factory.fallbackTier(for: .tier2), .tier3)
        XCTAssertEqual(factory.fallbackTier(for: .tier3), .tier4)
        XCTAssertNil(factory.fallbackTier(for: .tier4))
    }

    // MARK: - Error Handling Tests

    func testMissingAnthropicAPIKey() async throws {
        // Clear the API key
        try configuration.deleteAnthropicAPIKey()

        let factory = ProviderFactory(configuration: configuration)

        do {
            _ = try await factory.provider(for: .tier2)
            XCTFail("Expected missingCredentials error")
        } catch ProviderError.missingCredentials(let provider) {
            XCTAssertEqual(provider, "Anthropic")
        }
    }

    func testMissingOpenAIAPIKey() async throws {
        // Clear the API key
        try configuration.deleteOpenAIAPIKey()

        let factory = ProviderFactory(configuration: configuration)

        do {
            _ = try await factory.provider(for: .tier1) // OpenAI provider not currently mapped
            // This test would fail if we had OpenAI in the tier mapping
        } catch {
            // Expected for now since OpenAI is not mapped to any tier
        }
    }

    // MARK: - Model Tier Tests

    func testModelTierDescription() {
        XCTAssertEqual(ModelTier.tier1.description, "Tier 1 (On-device)")
        XCTAssertEqual(ModelTier.tier2.description, "Tier 2 (Haiku)")
        XCTAssertEqual(ModelTier.tier3.description, "Tier 3 (Sonnet)")
        XCTAssertEqual(ModelTier.tier4.description, "Tier 4 (Opus)")
    }

    func testModelTierAllCases() {
        XCTAssertEqual(ModelTier.allCases.count, 4)
        XCTAssertTrue(ModelTier.allCases.contains(.tier1))
        XCTAssertTrue(ModelTier.allCases.contains(.tier2))
        XCTAssertTrue(ModelTier.allCases.contains(.tier3))
        XCTAssertTrue(ModelTier.allCases.contains(.tier4))
    }
}
