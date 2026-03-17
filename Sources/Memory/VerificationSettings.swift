//
//  VerificationSettings.swift
//  Foundation Model Router
//
//  Settings and preferences for relationship verification workflows.
//  Part of VerificationBrowser parallel implementation.
//

import Foundation

/// Manages verification settings and preferences
public actor VerificationSettingsManager {
    public static let shared = VerificationSettingsManager()

    private let defaults = UserDefaults.standard
    private let keyPrefix = "VerificationSettings."

    private init() {}

    // MARK: - Settings Model

    /// User preferences for verification workflow
    public struct VerificationSettings: Codable, Sendable {
        public var autoApproveThreshold: Double = 0.90
        public var autoRejectThreshold: Double = 0.40
        public var enableInlinePrompts: Bool = true
        public var promptIntervalMinutes: Int = 5
        public var maxInlineItems: Int = 3

        public init() {}

        public init(
            autoApproveThreshold: Double = 0.90,
            autoRejectThreshold: Double = 0.40,
            enableInlinePrompts: Bool = true,
            promptIntervalMinutes: Int = 5,
            maxInlineItems: Int = 3
        ) {
            self.autoApproveThreshold = autoApproveThreshold
            self.autoRejectThreshold = autoRejectThreshold
            self.enableInlinePrompts = enableInlinePrompts
            self.promptIntervalMinutes = promptIntervalMinutes
            self.maxInlineItems = maxInlineItems
        }
    }

    // MARK: - Get/Set Operations

    /// Get current settings
    public func getSettings() -> VerificationSettings {
        guard let data = defaults.data(forKey: keyPrefix + "settings"),
              let settings = try? JSONDecoder().decode(VerificationSettings.self, from: data) else {
            return VerificationSettings()
        }
        return settings
    }

    /// Update settings
    public func updateSettings(_ settings: VerificationSettings) throws {
        let data = try JSONEncoder().encode(settings)
        defaults.set(data, forKey: keyPrefix + "settings")
    }

    /// Reset to defaults
    public func resetToDefaults() {
        defaults.removeObject(forKey: keyPrefix + "settings")
    }

    // MARK: - Individual Setting Updates

    /// Update auto-approve threshold
    public func setAutoApproveThreshold(_ threshold: Double) throws {
        var settings = getSettings()
        settings.autoApproveThreshold = min(max(threshold, 0.0), 1.0)
        try updateSettings(settings)
    }

    /// Update auto-reject threshold
    public func setAutoRejectThreshold(_ threshold: Double) throws {
        var settings = getSettings()
        settings.autoRejectThreshold = min(max(threshold, 0.0), 1.0)
        try updateSettings(settings)
    }

    /// Toggle inline prompts
    public func setEnableInlinePrompts(_ enabled: Bool) throws {
        var settings = getSettings()
        settings.enableInlinePrompts = enabled
        try updateSettings(settings)
    }

    /// Update prompt interval
    public func setPromptIntervalMinutes(_ minutes: Int) throws {
        var settings = getSettings()
        settings.promptIntervalMinutes = max(minutes, 1)
        try updateSettings(settings)
    }

    /// Update max inline items
    public func setMaxInlineItems(_ count: Int) throws {
        var settings = getSettings()
        settings.maxInlineItems = max(count, 1)
        try updateSettings(settings)
    }
}
