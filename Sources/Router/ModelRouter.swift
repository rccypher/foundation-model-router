import Foundation
import Models

/// Actor responsible for routing queries to appropriate model tiers
/// Implements FR-013 through FR-018, FR-024, FR-027, FR-028, FR-030
public actor ModelRouter {

    // MARK: - Configuration

    /// Routing weight configuration (FR-030)
    private var weights: RouterWeights

    /// Tier configurations
    private let tierConfigs: [ModelTierConfig]

    /// Fallback configuration
    private let fallbackConfig: FallbackConfig

    /// Hysteresis counter for step-down (FR-028)
    /// Tracks consecutive turns below current tier threshold
    private var stepDownCounter: Int = 0

    /// Current tier (for hysteresis tracking)
    private var currentTier: Int = 1

    /// Battery-aware routing enabled (FR-027)
    private let batteryAwareEnabled: Bool

    // MARK: - Initialization

    public init(
        weights: RouterWeights = .default,
        tierConfigs: [ModelTierConfig] = ModelTierConfig.defaultTiers,
        fallbackConfig: FallbackConfig = .default,
        batteryAwareEnabled: Bool = true
    ) {
        self.weights = weights
        self.tierConfigs = tierConfigs
        self.fallbackConfig = fallbackConfig
        self.batteryAwareEnabled = batteryAwareEnabled
    }

    // MARK: - Routing Decision

    /// Route a query to the appropriate tier
    /// FR-024 execution order: memory retrieval → heuristic scoring → tier selection → dispatch
    ///
    /// - Parameters:
    ///   - query: User query text
    ///   - memoryCount: Number of memories retrieved (from pre-routing retrieval pass)
    ///   - manualTier: User-selected tier override (nil for automatic)
    ///   - onBattery: Whether device is on battery power
    /// - Returns: Routing decision with selected tier and signals
    public func route(
        query: String,
        memoryCount: Int = 0,
        manualTier: Int? = nil,
        onBattery: Bool = false
    ) -> RoutingDecision {

        // Manual override takes precedence (Section 3.6)
        if let tier = manualTier {
            stepDownCounter = 0 // Reset hysteresis on manual override (FR-028)
            currentTier = tier
            return RoutingDecision(
                selectedTier: tier,
                score: 1.0,
                dominantSignal: .manual,
                signals: [:],
                isManualOverride: true,
                memoriesInjected: memoryCount
            )
        }

        // Evaluate complexity signals
        let signals = ComplexityEvaluator.evaluateSignals(query: query, memoryCount: memoryCount)

        // Calculate composite score
        let score = calculateCompositeScore(signals: signals)

        // Apply hard override rules (Section 3.6)
        var selectedTier = tierFromScore(score)
        var dominantSignal = determineDominantSignal(signals: signals)

        // Hard override: pasted document > 4000 characters → Tier 3 minimum
        if query.count > 4000 {
            selectedTier = max(selectedTier, 3)
            dominantSignal = .length
        }

        // Hard override: safety-sensitive domain → Tier 3 minimum floor
        if signals["domain_markers"] ?? 0.0 >= 0.9 {
            selectedTier = max(selectedTier, 3)
            dominantSignal = .sensitive
        }

        // Hard override: no network connectivity → Tier 1 only (would be passed via parameter)
        // Implemented by caller passing manualTier: 1

        // Hard override: on-device unavailable → Tier 2 minimum (FR-010)
        // This would be handled by the provider registry, but we can signal it
        if !isTierAvailable(1) && selectedTier == 1 {
            selectedTier = fallbackConfig.onDeviceUnavailableFallback
        }

        // Battery-aware routing (FR-027): cap at Tier 2 on battery
        if batteryAwareEnabled && onBattery {
            selectedTier = min(selectedTier, 2)
        }

        // Apply hysteresis (FR-028)
        selectedTier = applyHysteresis(suggestedTier: selectedTier)

        // Ambiguity zone adjustment (Section 3.1): ±0.03 → higher tier
        if isInAmbiguityZone(score: score) {
            selectedTier = min(selectedTier + 1, 4)
            dominantSignal = .ambiguity
        }

        // Update current tier for next hysteresis calculation
        currentTier = selectedTier

        return RoutingDecision(
            selectedTier: selectedTier,
            score: score,
            dominantSignal: dominantSignal,
            signals: signals,
            isManualOverride: false,
            memoriesInjected: memoryCount
        )
    }

    // MARK: - Score Calculation

    /// Calculate weighted composite score from signals
    /// FR-030: Named weight constants, user-tunable via Settings
    private func calculateCompositeScore(signals: [String: Float]) -> Float {
        let tokenScore = signals["token_count"] ?? 0.0
        let codeScore = signals["code_presence"] ?? 0.0
        let reasoningScore = signals["reasoning_depth"] ?? 0.0
        let domainScore = signals["domain_markers"] ?? 0.0
        let memoryScore = signals["memory_needs"] ?? 0.0
        let outputScore = signals["output_format"] ?? 0.0

        // Weighted sum (FR-015, FR-030)
        let composite = (
            tokenScore * weights.tokenCountWeight +
            codeScore * weights.codePresenceWeight +
            reasoningScore * weights.reasoningDepthWeight +
            domainScore * weights.domainMarkersWeight +
            memoryScore * weights.memoryNeedsWeight +
            outputScore * weights.outputFormatWeight
        )

        // Normalize by total weight
        let totalWeight = weights.tokenCountWeight +
                         weights.codePresenceWeight +
                         weights.reasoningDepthWeight +
                         weights.domainMarkersWeight +
                         weights.memoryNeedsWeight +
                         weights.outputFormatWeight

        return composite / totalWeight
    }

    /// Map composite score to tier
    /// Section 3.1: Score bands with ambiguity zones
    private func tierFromScore(_ score: Float) -> Int {
        switch score {
        case 0.0..<0.25:
            return 1
        case 0.25..<0.50:
            return 2
        case 0.50..<0.75:
            return 3
        default:
            return 4
        }
    }

    /// Determine dominant signal (highest absolute contribution)
    private func determineDominantSignal(signals: [String: Float]) -> DominantSignal {
        guard let maxSignal = signals.max(by: { $0.value < $1.value }) else {
            return .conversational
        }

        switch maxSignal.key {
        case "code_presence":
            return .code
        case "reasoning_depth":
            return .math
        case "token_count":
            return .length
        case "domain_markers":
            return .sensitive
        case "memory_needs":
            return .memory
        case "output_format":
            return maxSignal.value > 0.5 ? .ambiguity : .conversational
        default:
            return .conversational
        }
    }

    /// Check if score is in ambiguity zone (±0.03 of tier boundary)
    /// Section 3.1: Ambiguity zone triggers upward tier shift
    private func isInAmbiguityZone(score: Float) -> Bool {
        let boundaries: [Float] = [0.25, 0.50, 0.75]
        return boundaries.contains { abs(score - $0) <= 0.03 }
    }

    // MARK: - Hysteresis (FR-028)

    /// Apply tier step-down hysteresis
    /// Stepping up: immediate
    /// Stepping down: requires 3 consecutive turns below threshold
    private func applyHysteresis(suggestedTier: Int) -> Int {
        // Stepping up is immediate
        if suggestedTier > currentTier {
            stepDownCounter = 0
            return suggestedTier
        }

        // Same tier: no change
        if suggestedTier == currentTier {
            stepDownCounter = 0
            return currentTier
        }

        // Stepping down: increment counter
        stepDownCounter += 1

        // Step down only after 3 consecutive turns
        if stepDownCounter >= 3 {
            stepDownCounter = 0
            return suggestedTier
        }

        // Not enough consecutive turns, stay at current tier
        return currentTier
    }

    // MARK: - Tier Availability

    /// Check if a tier is available
    /// Used for fallback logic (FR-010, FR-011)
    private func isTierAvailable(_ tier: Int) -> Bool {
        return tierConfigs.first(where: { $0.tier == tier })?.isEnabled ?? false
    }

    /// Get next higher tier for fallback escalation
    /// FR-011: Escalate to next higher tier on error
    public func getNextHigherTier(from tier: Int) -> Int? {
        guard fallbackConfig.enableTierEscalation else { return nil }

        let nextTier = tier + 1
        let maxTier = fallbackConfig.maxEscalationTier ?? 4

        if nextTier <= maxTier && isTierAvailable(nextTier) {
            return nextTier
        }

        return nil
    }

    // MARK: - Configuration Updates

    /// Update routing weights (FR-016)
    /// Called from Settings → Routing → Weight Tuning
    public func updateWeights(_ newWeights: RouterWeights) {
        self.weights = newWeights
    }

    /// Reset hysteresis counter (called on session start/clear)
    public func resetHysteresis() {
        stepDownCounter = 0
        currentTier = 1
    }
}

// MARK: - Router Weights

/// Configurable routing weights (FR-016, FR-030)
/// All weights user-tunable via Settings → Routing → Advanced → Weight Tuning
public struct RouterWeights: Sendable {
    public var tokenCountWeight: Float
    public var codePresenceWeight: Float
    public var reasoningDepthWeight: Float
    public var domainMarkersWeight: Float
    public var memoryNeedsWeight: Float
    public var outputFormatWeight: Float

    public init(
        tokenCountWeight: Float = 1.0,
        codePresenceWeight: Float = 1.5,
        reasoningDepthWeight: Float = 1.3,
        domainMarkersWeight: Float = 1.8,
        memoryNeedsWeight: Float = 1.2,
        outputFormatWeight: Float = 0.8
    ) {
        self.tokenCountWeight = tokenCountWeight
        self.codePresenceWeight = codePresenceWeight
        self.reasoningDepthWeight = reasoningDepthWeight
        self.domainMarkersWeight = domainMarkersWeight
        self.memoryNeedsWeight = memoryNeedsWeight
        self.outputFormatWeight = outputFormatWeight
    }

    /// Default weights based on FR-015 signal importance
    /// FR-030: Domain markers (legal/medical/financial) weighted highest (1.8)
    /// Code presence weighted second (1.5) for accuracy on technical queries
    /// Reasoning depth third (1.3) for multi-step problems
    /// Memory needs fourth (1.2) for context-heavy queries
    /// Token count baseline (1.0) as fundamental signal
    /// Output format lowest (0.8) as secondary indicator
    public static let `default` = RouterWeights()
}
