import Foundation

/// Configuration for a single model tier
public struct ModelTierConfig: Sendable {
    /// Tier number (1-4)
    public let tier: Int

    /// Provider name (e.g., "anthropic", "openai", "apple")
    public let provider: String

    /// Model identifier (e.g., "claude-sonnet-4-6")
    public let modelID: String

    /// Human-readable model name
    public let displayName: String

    /// Maximum context window in tokens
    public let contextWindow: Int

    /// Estimated cost per million tokens (input)
    public let costPerMillionTokensInput: Double?

    /// Estimated cost per million tokens (output)
    public let costPerMillionTokensOutput: Double?

    /// Expected latency category
    public let latencyClass: LatencyClass

    /// Whether this tier is enabled
    public let isEnabled: Bool

    public init(
        tier: Int,
        provider: String,
        modelID: String,
        displayName: String,
        contextWindow: Int,
        costPerMillionTokensInput: Double? = nil,
        costPerMillionTokensOutput: Double? = nil,
        latencyClass: LatencyClass,
        isEnabled: Bool = true
    ) {
        self.tier = tier
        self.provider = provider
        self.modelID = modelID
        self.displayName = displayName
        self.contextWindow = contextWindow
        self.costPerMillionTokensInput = costPerMillionTokensInput
        self.costPerMillionTokensOutput = costPerMillionTokensOutput
        self.latencyClass = latencyClass
        self.isEnabled = isEnabled
    }

    /// Default tier configurations per FR-002
    public static let defaultTiers: [ModelTierConfig] = [
        ModelTierConfig(
            tier: 1,
            provider: "apple",
            modelID: "foundation-model-on-device",
            displayName: "Apple Intelligence",
            contextWindow: 8192, // Conservative estimate - actual may vary
            costPerMillionTokensInput: 0.0,
            costPerMillionTokensOutput: 0.0,
            latencyClass: .ultrafast
        ),
        ModelTierConfig(
            tier: 2,
            provider: "anthropic",
            modelID: "claude-haiku-4-5-20251001",
            displayName: "Claude Haiku 4.5",
            contextWindow: 200_000,
            costPerMillionTokensInput: 0.80,
            costPerMillionTokensOutput: 4.00,
            latencyClass: .fast
        ),
        ModelTierConfig(
            tier: 3,
            provider: "anthropic",
            modelID: "claude-sonnet-4-6",
            displayName: "Claude Sonnet 4.6",
            contextWindow: 200_000,
            costPerMillionTokensInput: 3.00,
            costPerMillionTokensOutput: 15.00,
            latencyClass: .moderate
        ),
        ModelTierConfig(
            tier: 4,
            provider: "anthropic",
            modelID: "claude-opus-4-6",
            displayName: "Claude Opus 4.6",
            contextWindow: 200_000,
            costPerMillionTokensInput: 15.00,
            costPerMillionTokensOutput: 75.00,
            latencyClass: .slow
        )
    ]
}

/// Expected latency class for a model
public enum LatencyClass: String, Sendable {
    case ultrafast  // < 200ms first token (on-device)
    case fast       // 200-500ms first token
    case moderate   // 500-1500ms first token
    case slow       // > 1500ms first token
}

/// Fallback behavior configuration per FR-010, FR-011
public struct FallbackConfig: Sendable {
    /// Tier to use when on-device model is unavailable (FR-010)
    public let onDeviceUnavailableFallback: Int

    /// Whether to enable tier escalation on errors (FR-011)
    public let enableTierEscalation: Bool

    /// Maximum tier to escalate to (nil = no limit)
    public let maxEscalationTier: Int?

    public init(
        onDeviceUnavailableFallback: Int = 2,
        enableTierEscalation: Bool = true,
        maxEscalationTier: Int? = 4
    ) {
        self.onDeviceUnavailableFallback = onDeviceUnavailableFallback
        self.enableTierEscalation = enableTierEscalation
        self.maxEscalationTier = maxEscalationTier
    }

    public static let `default` = FallbackConfig()
}
