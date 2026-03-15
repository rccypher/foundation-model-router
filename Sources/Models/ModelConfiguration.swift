//
//  ModelConfiguration.swift
//  Foundation Model Router
//
//  Configuration management with secure Keychain storage for API credentials.
//

import Foundation
import Security

/// Thread-safe configuration manager for model router settings and credentials
public actor ModelConfiguration {
    // MARK: - Properties

    private var enabledTiers: Set<ModelTier>
    private var maxFallbackAttempts: Int
    private var defaultTemperature: Double
    private var defaultMaxTokens: Int

    // Keychain service identifier
    private let keychainService = "com.foundationmodelrouter.credentials"

    // MARK: - Initialization

    public init(
        enabledTiers: Set<ModelTier> = Set(ModelTier.allCases),
        maxFallbackAttempts: Int = 2,
        defaultTemperature: Double = 0.7,
        defaultMaxTokens: Int = 4096
    ) {
        self.enabledTiers = enabledTiers
        self.maxFallbackAttempts = max(0, maxFallbackAttempts)
        self.defaultTemperature = min(1.0, max(0.0, defaultTemperature))
        self.defaultMaxTokens = max(1, defaultMaxTokens)
    }

    // MARK: - Tier Management

    public func isTierEnabled(_ tier: ModelTier) -> Bool {
        return enabledTiers.contains(tier)
    }

    public func enableTier(_ tier: ModelTier) {
        enabledTiers.insert(tier)
    }

    public func disableTier(_ tier: ModelTier) {
        enabledTiers.remove(tier)
    }

    public func getEnabledTiers() -> Set<ModelTier> {
        return enabledTiers
    }

    // MARK: - Configuration Parameters

    public func getMaxFallbackAttempts() -> Int {
        return maxFallbackAttempts
    }

    public func setMaxFallbackAttempts(_ attempts: Int) {
        self.maxFallbackAttempts = max(0, attempts)
    }

    public func getDefaultTemperature() -> Double {
        return defaultTemperature
    }

    public func setDefaultTemperature(_ temperature: Double) {
        self.defaultTemperature = min(1.0, max(0.0, temperature))
    }

    public func getDefaultMaxTokens() -> Int {
        return defaultMaxTokens
    }

    public func setDefaultMaxTokens(_ tokens: Int) {
        self.defaultMaxTokens = max(1, tokens)
    }

    // MARK: - API Key Management (Anthropic)

    nonisolated public func setAnthropicAPIKey(_ key: String) throws {
        try saveToKeychain(key: key, account: "anthropic")
    }

    nonisolated public func getAnthropicAPIKey() throws -> String? {
        return try loadFromKeychain(account: "anthropic")
    }

    nonisolated public func deleteAnthropicAPIKey() throws {
        try deleteFromKeychain(account: "anthropic")
    }

    // MARK: - API Key Management (OpenAI)

    nonisolated public func setOpenAIAPIKey(_ key: String) throws {
        try saveToKeychain(key: key, account: "openai")
    }

    nonisolated public func getOpenAIAPIKey() throws -> String? {
        return try loadFromKeychain(account: "openai")
    }

    nonisolated public func deleteOpenAIAPIKey() throws {
        try deleteFromKeychain(account: "openai")
    }

    // MARK: - Validation

    /// Validate the current configuration
    public func validateConfiguration() throws {
        // Check if any Anthropic tiers are enabled
        let anthropicTiers: Set<ModelTier> = [.tier2, .tier3, .tier4]
        let enabledAnthropicTiers = enabledTiers.intersection(anthropicTiers)

        if !enabledAnthropicTiers.isEmpty {
            // Verify Anthropic API key exists
            guard let apiKey = try getAnthropicAPIKey(), !apiKey.isEmpty else {
                throw ConfigurationError.missingCredentials(
                    "Anthropic",
                    tiers: Array(enabledAnthropicTiers).sorted { $0.rawValue < $1.rawValue }
                )
            }
        }

        // Additional validation could be added here:
        // - Verify API key format
        // - Check network connectivity
        // - Validate tier combinations
    }

    // MARK: - Private Keychain Methods

    nonisolated private func saveToKeychain(key: String, account: String) throws {
        guard let data = key.data(using: .utf8) else {
            throw ConfigurationError.keychainError("Failed to encode API key")
        }

        // Build query
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]

        // Delete existing item if present
        SecItemDelete(query as CFDictionary)

        // Add new item
        let status = SecItemAdd(query as CFDictionary, nil)

        guard status == errSecSuccess else {
            throw ConfigurationError.keychainError("Failed to save to keychain (status: \(status))")
        }
    }

    nonisolated private func loadFromKeychain(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess else {
            throw ConfigurationError.keychainError("Failed to load from keychain (status: \(status))")
        }

        guard let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            throw ConfigurationError.keychainError("Failed to decode API key")
        }

        return key
    }

    nonisolated private func deleteFromKeychain(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)

        // Success if item was deleted or didn't exist
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ConfigurationError.keychainError("Failed to delete from keychain (status: \(status))")
        }
    }
}

