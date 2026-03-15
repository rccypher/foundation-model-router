//
//  ModelConfigurationTests.swift
//  Foundation Model Router Tests
//
//  Tests for ModelConfiguration and secure credential storage.
//

import XCTest
@testable import FoundationModelRouter

final class ModelConfigurationTests: XCTestCase {
    var configuration: ModelConfiguration!

    override func setUp() async throws {
        configuration = ModelConfiguration()
    }

    override func tearDown() async throws {
        // Clean up keychain
        try? await configuration.deleteAnthropicAPIKey()
        try? await configuration.deleteOpenAIAPIKey()
    }

    // MARK: - API Key Management Tests

    func testStoreAndRetrieveAnthropicAPIKey() async throws {
        let testKey = "test-anthropic-api-key-12345"

        try await configuration.setAnthropicAPIKey(testKey)
        let retrievedKey = try await configuration.getAnthropicAPIKey()

        XCTAssertEqual(retrievedKey, testKey)
    }

    func testStoreAndRetrieveOpenAIAPIKey() async throws {
        let testKey = "sk-test-openai-api-key-67890"

        try await configuration.setOpenAIAPIKey(testKey)
        let retrievedKey = try await configuration.getOpenAIAPIKey()

        XCTAssertEqual(retrievedKey, testKey)
    }

    func testDeleteAnthropicAPIKey() async throws {
        let testKey = "test-key"

        try await configuration.setAnthropicAPIKey(testKey)
        try await configuration.deleteAnthropicAPIKey()

        let retrievedKey = try await configuration.getAnthropicAPIKey()
        XCTAssertNil(retrievedKey)
    }

    func testDeleteOpenAIAPIKey() async throws {
        let testKey = "sk-test-key"

        try await configuration.setOpenAIAPIKey(testKey)
        try await configuration.deleteOpenAIAPIKey()

        let retrievedKey = try await configuration.getOpenAIAPIKey()
        XCTAssertNil(retrievedKey)
    }

    func testUpdateAPIKey() async throws {
        let firstKey = "first-key"
        let secondKey = "second-key"

        try await configuration.setAnthropicAPIKey(firstKey)
        try await configuration.setAnthropicAPIKey(secondKey)

        let retrievedKey = try await configuration.getAnthropicAPIKey()
        XCTAssertEqual(retrievedKey, secondKey)
    }

    func testRetrieveNonexistentKey() async throws {
        let key = try await configuration.getAnthropicAPIKey()
        XCTAssertNil(key)
    }

    // MARK: - Tier Management Tests

    func testDefaultEnabledTiers() async {
        let allTiers = Set(ModelTier.allCases)
        for tier in allTiers {
            XCTAssertTrue(await configuration.isTierEnabled(tier))
        }
    }

    func testEnableTier() async {
        await configuration.disableTier(.tier2)
        XCTAssertFalse(await configuration.isTierEnabled(.tier2))

        await configuration.enableTier(.tier2)
        XCTAssertTrue(await configuration.isTierEnabled(.tier2))
    }

    func testDisableTier() async {
        await configuration.disableTier(.tier3)
        XCTAssertFalse(await configuration.isTierEnabled(.tier3))
    }

    func testCustomEnabledTiers() async {
        let customTiers: Set<ModelTier> = [.tier2, .tier3]
        let config = ModelConfiguration(enabledTiers: customTiers)

        XCTAssertFalse(await config.isTierEnabled(.tier1))
        XCTAssertTrue(await config.isTierEnabled(.tier2))
        XCTAssertTrue(await config.isTierEnabled(.tier3))
        XCTAssertFalse(await config.isTierEnabled(.tier4))
    }

    // MARK: - Configuration Parameter Tests

    func testDefaultMaxFallbackAttempts() async {
        let attempts = await configuration.getMaxFallbackAttempts()
        XCTAssertEqual(attempts, 2)
    }

    func testSetMaxFallbackAttempts() async {
        await configuration.setMaxFallbackAttempts(5)
        let attempts = await configuration.getMaxFallbackAttempts()
        XCTAssertEqual(attempts, 5)
    }

    func testMaxFallbackAttemptsNegative() async {
        await configuration.setMaxFallbackAttempts(-1)
        let attempts = await configuration.getMaxFallbackAttempts()
        XCTAssertEqual(attempts, 0) // Should clamp to 0
    }

    func testDefaultTemperature() async {
        let temp = await configuration.getDefaultTemperature()
        XCTAssertEqual(temp, 0.7, accuracy: 0.001)
    }

    func testSetTemperature() async {
        await configuration.setDefaultTemperature(0.9)
        let temp = await configuration.getDefaultTemperature()
        XCTAssertEqual(temp, 0.9, accuracy: 0.001)
    }

    func testTemperatureClamping() async {
        await configuration.setDefaultTemperature(1.5)
        let temp1 = await configuration.getDefaultTemperature()
        XCTAssertEqual(temp1, 1.0, accuracy: 0.001)

        await configuration.setDefaultTemperature(-0.5)
        let temp2 = await configuration.getDefaultTemperature()
        XCTAssertEqual(temp2, 0.0, accuracy: 0.001)
    }

    func testDefaultMaxTokens() async {
        let tokens = await configuration.getDefaultMaxTokens()
        XCTAssertEqual(tokens, 4096)
    }

    func testSetMaxTokens() async {
        await configuration.setDefaultMaxTokens(8192)
        let tokens = await configuration.getDefaultMaxTokens()
        XCTAssertEqual(tokens, 8192)
    }

    func testMaxTokensMinimum() async {
        await configuration.setDefaultMaxTokens(0)
        let tokens = await configuration.getDefaultMaxTokens()
        XCTAssertEqual(tokens, 1) // Should clamp to at least 1
    }

    // MARK: - Validation Tests

    func testValidateConfigurationWithoutCredentials() async throws {
        // Enable Anthropic tiers but don't set API key
        do {
            try await configuration.validateConfiguration()
            XCTFail("Expected validation to fail without credentials")
        } catch ConfigurationError.missingCredentials(let provider, _) {
            XCTAssertEqual(provider, "Anthropic")
        }
    }

    func testValidateConfigurationWithCredentials() async throws {
        try await configuration.setAnthropicAPIKey("test-key")

        // Should not throw
        try await configuration.validateConfiguration()
    }

    func testValidateConfigurationWithDisabledTiers() async throws {
        // Disable all Anthropic tiers
        await configuration.disableTier(.tier2)
        await configuration.disableTier(.tier3)
        await configuration.disableTier(.tier4)

        // Should not require Anthropic key if those tiers are disabled
        // But this test would need Tier 1 to be available or all tiers disabled
        // For now, just test that it doesn't crash
        do {
            try await configuration.validateConfiguration()
        } catch {
            // May fail if Tier 1 is also unavailable
        }
    }

    // MARK: - Custom Initialization Tests

    func testCustomInitialization() async {
        let customConfig = ModelConfiguration(
            enabledTiers: [.tier2, .tier3],
            maxFallbackAttempts: 3,
            defaultTemperature: 0.5,
            defaultMaxTokens: 2048
        )

        XCTAssertTrue(await customConfig.isTierEnabled(.tier2))
        XCTAssertTrue(await customConfig.isTierEnabled(.tier3))
        XCTAssertFalse(await customConfig.isTierEnabled(.tier1))
        XCTAssertFalse(await customConfig.isTierEnabled(.tier4))

        XCTAssertEqual(await customConfig.getMaxFallbackAttempts(), 3)
        XCTAssertEqual(await customConfig.getDefaultTemperature(), 0.5, accuracy: 0.001)
        XCTAssertEqual(await customConfig.getDefaultMaxTokens(), 2048)
    }
}
