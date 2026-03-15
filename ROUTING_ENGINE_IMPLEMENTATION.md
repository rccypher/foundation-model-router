# Foundation Model Router - Routing Engine Implementation

This document describes the routing engine implementation for the Foundation Model Router macOS application.

## Overview

The routing engine intelligently routes user queries to one of four model tiers based on query complexity, domain sensitivity, and resource constraints. The implementation follows requirements FR-001 through FR-004, FR-013 through FR-018, and FR-024 through FR-028.

## Architecture

### Core Components

1. **ModelRouter** (`/Sources/Router/ModelRouter.swift`)
   - Swift actor for thread-safe routing decisions
   - Evaluates query complexity and applies routing rules
   - Implements hysteresis for tier step-down (FR-028)
   - Supports battery-aware routing (FR-027)
   - Configurable weights for signal tuning (FR-016, FR-030)

2. **ComplexityEvaluator** (`/Sources/Router/ComplexityEvaluator.swift`)
   - Scores queries across 6 dimensions (FR-015):
     - Token count
     - Code presence
     - Reasoning depth
     - Domain markers (legal/medical/financial)
     - Memory needs
     - Output format complexity
   - All scores normalized to 0.0-1.0 range
   - Detects query types (factual, reasoning, creative, code)

3. **RoutingDecision** (`/Sources/Models/RoutingDecision.swift`)
   - Immutable result of routing operation
   - Contains selected tier, composite score, dominant signal
   - Tracks manual overrides and memory injection count
   - Used by overlay UI footer (FR-031) and correction loop (FR-UI-037)

4. **ModelTierConfig** (`/Sources/Models/ModelTierConfig.swift`)
   - Defines 4 tiers with default models (FR-002)
   - Configurable fallback behavior (FR-010, FR-011)
   - Context window and cost metadata per tier

## Routing Algorithm

### Decision Flow (FR-024)

```
1. Memory Retrieval (≤50ms)
   └─> Retrieve relevant memories from vector store

2. Signal Evaluation
   ├─> Token count estimation (~1.3 tokens/word)
   ├─> Code presence detection (keywords, blocks, languages)
   ├─> Reasoning depth analysis (multi-step, expert keywords)
   ├─> Domain marker detection (technical, sensitive)
   ├─> Memory needs scoring (based on retrieval count)
   └─> Output format complexity

3. Composite Score Calculation
   └─> Weighted sum of signals (configurable weights)

4. Tier Mapping
   ├─> Score 0.00-0.25 → Tier 1
   ├─> Score 0.25-0.50 → Tier 2
   ├─> Score 0.50-0.75 → Tier 3
   └─> Score 0.75-1.00 → Tier 4

5. Hard Override Rules (Section 3.6)
   ├─> Manual tier selection → Use manual tier
   ├─> Document > 4000 chars → Tier 3 minimum
   ├─> Legal/medical/financial → Tier 3 minimum
   ├─> On battery → Tier 2 maximum
   └─> On-device unavailable → Tier 2 minimum

6. Ambiguity Zone Adjustment (Section 3.1)
   └─> Score within ±0.03 of boundary → Step up one tier

7. Hysteresis Application (FR-028)
   ├─> Step up: Immediate
   └─> Step down: Requires 3 consecutive turns below threshold

8. Return RoutingDecision
```

### Signal Weights (FR-030)

Default weights are tuned based on signal importance:

```swift
RouterWeights(
    tokenCountWeight: 1.0,      // Baseline
    codePresenceWeight: 1.5,    // High - technical accuracy critical
    reasoningDepthWeight: 1.3,  // High - complex problems need capability
    domainMarkersWeight: 1.8,   // Highest - legal/medical/financial safety
    memoryNeedsWeight: 1.2,     // Medium-high - context matters
    outputFormatWeight: 0.8     // Lower - secondary indicator
)
```

Users can tune these via Settings → Routing → Advanced → Weight Tuning.

### Hysteresis Mechanism (FR-028)

Prevents tier-bouncing mid-conversation:

- **Stepping up**: Immediate when query scores above current tier
- **Stepping down**: Requires 3 consecutive turns below current tier threshold
- Counter resets on any upward step or manual override
- Session-scoped, does not persist across sessions

Example:
```
Turn 1: Complex query → Tier 3
Turn 2: Simple query → Stay Tier 3 (counter: 1)
Turn 3: Simple query → Stay Tier 3 (counter: 2)
Turn 4: Simple query → Drop to Tier 1 (counter: 3)
```

### Hard Override Rules (Section 3.6)

These rules take absolute precedence:

| Condition | Action | FR Reference |
|-----------|--------|--------------|
| User manual tier selection | Use selected tier | Section 3.6 |
| Document > 4000 characters | Tier 3 minimum | Section 3.6 |
| Legal/medical/financial domain | Tier 3 minimum floor | Section 3.6, FR-015 |
| On battery power | Tier 2 maximum | FR-027 |
| No network connectivity | Tier 1 only | Section 3.6 |
| On-device model unavailable | Tier 2 minimum | FR-010 |

## Complexity Scoring

### Token Count
- Estimates using ~1.3 tokens per word
- Boundaries: <50 (T1), 50-200 (T2), 200-800 (T3), 800+ (T4)

### Code Presence
- Detects code blocks (```)
- Keywords: "write code", "generate", "implement", "refactor", "architecture"
- Language markers: swift, python, javascript, etc.
- Explanation vs. generation distinction

### Reasoning Depth
- Multi-step indicators: "analyze", "compare", "evaluate", "why", "how"
- Expert reasoning: "strategic", "nuanced", "trade-off", "implication"
- Mathematical: "calculate", "solve", "prove", "derive"
- Multiple questions or conditional logic

### Domain Markers
- **High-stakes (0.9 score)**: legal, medical, financial, compliance
- **Technical (0.6 score)**: API, database, security, authentication
- **Professional (0.5 score)**: strategy, business model, stakeholder

### Memory Needs
- Based on pre-routing memory retrieval count (FR-024)
- 0 memories: 0.0
- 1-2 memories: 0.3
- 3-4 memories: 0.5
- 5-10 memories: 0.7
- 10+ memories: 0.9

### Output Format
- Long-form indicators: "comprehensive", "detailed", "in-depth"
- Structured: "list", "steps", "outline", "document"
- Short answer: "what is", "define", "briefly"

## Fallback Behavior

### On-Device Unavailable (FR-010)
When Tier 1 (Apple on-device) is unavailable:
- Automatically fallback to Tier 2 (Haiku)
- No user notification required
- Graceful degradation

### Tier Escalation (FR-011)
On network/API errors:
- Attempt next higher tier (2→3, 3→4)
- Configurable maximum escalation tier (default: 4)
- Can be disabled via settings

## Testing

Comprehensive test suite in `/Tests/RouterTests/`:

### ModelRouterTests
- Simple query routing (Tier 1-2)
- Complex reasoning routing (Tier 3-4)
- Code query routing (Tier 3-4)
- Hard override rules
- Manual override behavior
- Memory context influence
- Hysteresis step-up/step-down
- Battery-aware routing
- Ambiguity zone handling
- Weight configuration impact

### ComplexityEvaluatorTests
- Token count scoring accuracy
- Code presence detection
- Reasoning depth classification
- Domain marker identification
- Memory needs scoring
- Output format detection
- Query type classification
- Ambiguous structure detection

## Placeholder Stubs

The following components have placeholder implementations for Phase 4:

1. **ContextInjector** (`/Sources/Memory/ContextInjector.swift`)
   - Memory injection profiles per tier
   - Token budget enforcement
   - Source annotation formatting
   - Provenance footer generation

2. **AnyLanguageModelAdapter** (`/Sources/Models/AnyLanguageModelAdapter.swift`)
   - Integration with github.com/mattt/AnyLanguageModel
   - FoundationModelsBackend (Tier 1)
   - AnthropicBackend (Tiers 2-4)
   - Streaming support (FR-008)
   - Cancellation support (FR-009)

## Usage Example

```swift
// Initialize router
let router = ModelRouter()

// Route a query (automatic)
let decision = await router.route(
    query: "Write a Swift function to implement binary search",
    memoryCount: 0,
    onBattery: false
)

print("Selected Tier: \(decision.selectedTier)")
print("Score: \(decision.score)")
print("Dominant Signal: \(decision.dominantSignal.displayName)")
print("Signals: \(decision.signals)")

// Route with manual override
let manualDecision = await router.route(
    query: "Same query",
    manualTier: 2  // Force Tier 2
)

// Update routing weights
await router.updateWeights(RouterWeights(
    tokenCountWeight: 1.0,
    codePresenceWeight: 2.0,  // Emphasize code detection
    reasoningDepthWeight: 1.3,
    domainMarkersWeight: 1.8,
    memoryNeedsWeight: 1.2,
    outputFormatWeight: 0.8
))

// Get next tier for fallback
if let nextTier = await router.getNextHigherTier(from: 2) {
    print("Fallback to Tier \(nextTier)")
}

// Reset hysteresis on new session
await router.resetHysteresis()
```

## Integration Points

### Phase 2 Integration (Current)
- `ModelRouter` ready for overlay integration
- `ComplexityEvaluator` functional for signal scoring
- `RoutingDecision` struct ready for UI footer display (FR-031)
- All hard override rules implemented

### Phase 3 Integration (Multi-Provider)
- `ModelTierConfig` ready for provider registry
- `FallbackConfig` ready for tier escalation logic
- Adapter pattern ready for AnyLanguageModel integration

### Phase 4 Integration (Memory System)
- `ContextInjector` stub ready for memory injection
- Memory count parameter ready for FR-024 execution order
- `MemoryRecord` type defined for future use

## Configuration

All routing configuration is user-tunable via Settings:

- **Routing → Thresholds**: Score band boundaries (FR-016)
- **Routing → Weights**: Signal weight tuning (FR-030)
- **Routing → Battery-Aware**: Enable/disable battery mode (FR-027)
- **Routing → Fallback**: Tier escalation settings (FR-011)
- **Routing → Explanation Mode**: Enable routing rationale (FR-018)

## Performance Characteristics

- **Classification time**: <5ms (synchronous, local heuristic - FR-013)
- **Memory retrieval budget**: ≤50ms (pre-routing pass - FR-024)
- **Total routing overhead**: <55ms per query
- **No network calls** for classification (FR-013)

## Future Enhancements (v2+)

1. **Correction Log Analysis** (FR-UI-037)
   - Track user tier corrections
   - Surface aggregate patterns in Weight Tuning UI
   - Manual weight adjustment based on patterns

2. **Query Caching**
   - Cache routing decisions for repeated queries
   - Invalidate on weight/config changes

3. **ML-based Signal Detection**
   - Replace keyword-based detection with fine-tuned model
   - Train on correction log data

4. **Dynamic Weight Adjustment**
   - Automatic weight tuning from correction feedback
   - A/B testing of weight configurations

## References

- REQUIREMENTS.md - Full functional requirements
- FR-001 to FR-004 - Core query processing
- FR-013 to FR-018 - Routing engine specs
- FR-024 - Dynamic re-evaluation and execution order
- FR-027 - Battery-aware routing
- FR-028 - Tier step-down hysteresis
- FR-030 - Named weight constants
- Section 3.1 - Score bands and ambiguity zones
- Section 3.6 - Hard override rules
