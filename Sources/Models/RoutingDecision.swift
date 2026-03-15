import Foundation

/// Routing decision produced by ModelRouter on every query
/// Consumed by ContextInjector, overlay footer, correction loop, and routing log
public struct RoutingDecision: Sendable {
    /// Selected tier (1-4)
    public let selectedTier: Int

    /// Composite heuristic score (0.0-1.0)
    public let score: Float

    /// Highest absolute-contribution signal
    public let dominantSignal: DominantSignal

    /// Signal name → normalized contribution (0.0-1.0)
    public let signals: [String: Float]

    /// True if user explicitly selected the tier
    public let isManualOverride: Bool

    /// Count of memories injected (0 if none or skipped)
    public let memoriesInjected: Int

    /// Decision timestamp
    public let timestamp: Date

    public init(
        selectedTier: Int,
        score: Float,
        dominantSignal: DominantSignal,
        signals: [String: Float],
        isManualOverride: Bool = false,
        memoriesInjected: Int = 0,
        timestamp: Date = Date()
    ) {
        self.selectedTier = selectedTier
        self.score = score
        self.dominantSignal = dominantSignal
        self.signals = signals
        self.isManualOverride = isManualOverride
        self.memoriesInjected = memoriesInjected
        self.timestamp = timestamp
    }
}

/// Dominant signal type for routing decisions
public enum DominantSignal: Sendable, Equatable {
    case code
    case math
    case length
    case conversational
    case sensitive
    case ambiguity
    case memory
    case manual

    /// Display string for overlay footer
    public var displayName: String {
        switch self {
        case .code:
            return "code generation detected"
        case .math:
            return "multi-step reasoning detected"
        case .length:
            return "long query detected"
        case .conversational:
            return "conversational query"
        case .sensitive:
            return "sensitive domain — elevated tier"
        case .ambiguity:
            return "complex multi-part query"
        case .memory:
            return "memory-rich context detected"
        case .manual:
            return "manually selected"
        }
    }
}
