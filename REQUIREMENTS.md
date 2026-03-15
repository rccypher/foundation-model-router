# Foundation Model Router — Requirements Document

> macOS application providing a Siri-like interface that intelligently routes queries to the most appropriate AI model tier.

---

## Executive Summary

A lightweight, native macOS application providing a unified natural language interface that intelligently routes user queries to the most appropriate AI model based on query complexity, latency requirements, and capability needs. The application presents as a minimal floating overlay (similar to Spotlight or Siri's compact mode) that can be invoked via keyboard shortcut and dismissed after use.

---

## Technology Decisions (Path A — Pure Native Swift)

> **Decision**: Pure native Swift/SwiftUI. No Python runtime, no local sidecar services, no Electron. Personal use — no App Store distribution.

### Foundation — Fork Sidekick
- **Source**: https://github.com/johnbean393/Sidekick (MIT)
- **Rationale**: Sidekick is a native Swift/SwiftUI macOS app that already implements the floating overlay window, keyboard shortcut invocation, OpenAI-compatible API integration, and basic RAG. Forking it eliminates weeks of boilerplate. All Sidekick code is replaced, extended, or retained as appropriate — it is the starting scaffold, not a dependency.
- **What we keep**: `NSPanel` overlay architecture, SwiftUI content hosting, menu bar icon, settings scaffold, OpenAI-compatible API client patterns.
- **What we replace/add**: Routing logic, Apple FoundationModel tier, full memory system, Gmail integration, Memory Browser UI.

### Model Abstraction — AnyLanguageModel
- **Source**: https://github.com/mattt/AnyLanguageModel (Swift Package)
- **Rationale**: Provides a unified Swift protocol wrapping Apple FoundationModels, Anthropic, OpenAI, MLX, and llama.cpp backends. Eliminates the need for a hand-rolled SSE streaming URLSession client and custom tier protocol. Tier switching is a backend swap, not a protocol change.
- **Replaces**: `Models/ModelTierProtocol.swift`, `API/AnthropicClient.swift` (custom SSE implementation)
- **Each tier maps to an AnyLanguageModel backend**:
  - Tier 1 → `FoundationModelsBackend` (on-device)
  - Tier 2 → `AnthropicBackend(model: "claude-haiku-4-5-20251001")`
  - Tier 3 → `AnthropicBackend(model: "claude-sonnet-4-6")`
  - Tier 4 → `AnthropicBackend(model: "claude-opus-4-6")`
- **Risk**: AnyLanguageModel is pre-1.0 (Nov 2025). Monitor for breaking changes; the abstraction layer makes it swappable if needed.

### Vector Search — VecturaKit
- **Source**: https://github.com/rryam/VecturaKit (MIT, Swift Package)
- **Rationale**: Swift-native on-device vector database with MLX-accelerated embeddings and hybrid BM25+vector search. Zero Python. Directly importable.
- **Usage**: In-memory vector index rebuilt from the encrypted GRDB store at launch. VecturaKit handles fast cosine similarity queries at retrieval time; GRDB+SQLCipher holds persistent encrypted storage.
- **Does NOT replace**: GRDB + SQLCipher — VecturaKit has no encryption at rest, so all persistent storage still goes through the SQLCipher layer. VecturaKit is the query-time acceleration layer only.
- **Embedding coexistence**: `EmbeddingService` computes 512-dim `[Float]` vectors via `NLEmbedding` (Apple NaturalLanguage framework). These vectors are passed directly to VecturaKit via its `insert(id:text:embedding:)` overload — VecturaKit performs ANN search only, it does not recompute embeddings. The 512-dim NLEmbedding vectors are also persisted in GRDB as the encrypted-at-rest backup. VecturaKit internal state is ephemeral (rebuilt from GRDB at launch). VecturaKit package MUST be pinned to an exact commit hash — the external-embedding overload must be verified on any version upgrade.

### On-Device Model — Apple FoundationModels Framework
- **Source**: Apple SDK (macOS 26, `import FoundationModels`) — no third-party package.
- **Usage**: Tier 1 inference, memory extraction pass, email classification pass. The `@Generable` macro enables structured JSON output for extraction prompts.

### Memory Persistent Store — GRDB + SQLCipher (unchanged)
- No existing Swift library provides encrypted vector storage with FTS5. GRDB + SQLCipher remains the right choice for the persistent encrypted memory store. VecturaKit provides the runtime vector index on top.

### What Has No Suitable Existing Library (built custom)
| Component | Reason |
|-----------|--------|
| `Routing/ModelRouter.swift` | No Swift complexity router exists |
| `Memory/MemoryExtractor.swift` | No Swift equivalent of Mem0's extraction pipeline |
| `Memory/ContextInjector.swift` | Tier-aware injection profiles are app-specific |
| `Email/GmailFetcher.swift` | Standard URLSession Gmail REST client |
| `Email/EmailClassifier.swift` | Heuristic + FoundationModels classification |
| `Email/EmailMemoryExtractor.swift` | Per-category extraction, most novel component |

---

## 1. Functional Requirements

### 1.1 Core Query Processing

**FR-001**: Accept plain text input and route it to exactly one AI model tier for processing.

**FR-002**: Support four model tiers. Each tier has a **default model** but is fully user-configurable — any supported model from any supported provider can be assigned to any tier:

| Tier | Default Model | Role |
|------|--------------|------|
| Tier 1 | Apple on-device Foundation Model (macOS 26+) | Fast, private, free |
| Tier 2 | `claude-haiku-4-5-20251001` | Low-cost cloud |
| Tier 3 | `claude-sonnet-4-6` | Mid-capability cloud |
| Tier 4 | `claude-opus-4-6` | High-capability cloud |

**FR-003**: Routing decisions shall be made automatically before dispatching the query.

**FR-004**: User may manually override automatic routing to select a specific tier. Mid-conversation downward override behavior (supplements FR-028): if the user selects a lower tier and accumulated history exceeds the target tier's context window: (1) show inline warning `"Switching to [TierName] — conversation history summarized to fit context window."`; (2) automatically summarize earlier turns using on-device FoundationModels (or truncate if unavailable) down to a ≤200-token summary block; (3) proceed with the override — no user confirmation required.

**FR-005**: Display the model used to generate each response.

**FR-006**: Support multi-turn conversation context within a single session.

**FR-007**: Allow the user to start a new session (clearing context) at any time.

**FR-006a — Session End Definition** (supplements FR-006, FR-012)
- A session ends after **30 minutes of overlay inactivity** (default, user-configurable in Settings: 5 / 15 / 30 / 60 min / never).
- A session also ends on explicit user clear: **Cmd+K** gesture in the overlay. No confirmation prompt for explicit clear (conversation history is ephemeral; persisted memories are unaffected).
- Session end clears in-memory conversation history only. Memory store is unaffected.
- When the overlay reopens after session expiry, it opens in a clean state with no prior context. No "resume session?" prompt is shown.
- The session timeout timer is measured from the last user query submission, not from overlay dismissal.

**FR-008**: Stream responses to the UI progressively as tokens are generated.

**FR-009**: Support cancellation of in-flight queries at any time.

**FR-010**: Gracefully degrade when the on-device Foundation Model is unavailable — Tier 2 (Haiku) becomes the lowest tier fallback.

**FR-011**: If a configured tier model is unavailable due to network/API error, attempt the next higher-capability tier (configurable maximum).

**FR-012**: Persist conversation history for the current session; optionally across sessions (user-configurable).

### 1.2 Routing Engine

**FR-013**: Classify each query using a local, synchronous heuristic algorithm — no network call required for classification.

**FR-014**: Routing decision shall include: selected tier, confidence score, and primary classification signals.

**FR-015**: Classification dimensions — weighted composite across:

| Signal | Tier 1 (Local) | Tier 2 | Tier 3 | Tier 4 |
|--------|---------------|--------|--------|--------|
| Token count | < 50 | 50–200 | 200–800 | 800+ |
| Code presence | None | Basic explanation | Generation / refactor | Architecture design |
| Reasoning depth | Factual | Linear | Multi-step | Nuanced / expert |
| Domain markers | None | Mild | Technical / professional | Legal / medical / financial |
| Memory needs | None | 1–2 facts | Hybrid RAG | Full history |
| Output format | Short answer | Short-form prose | Structured doc | Long-form / comprehensive |

Memory needs are assessed using the count and kinds of memories retrieved in the pre-routing retrieval pass (see FR-024). A query that surfaces 5+ high-confidence memories of kinds `project`, `relationship_network`, or `decision_context` exerts upward pressure on tier selection.

**FR-016**: Routing thresholds shall be configurable via a settings panel.

**FR-017**: Log each routing decision with signals (query content excluded by default).

**FR-018**: Support a "routing explanation" mode showing a brief rationale for the tier chosen.

**FR-031 — Routing Explanation Footer Display**

- The routing decision displays as a one-line footer in every overlay response, always visible (no toggle required).
- Format: `"Tier N (ModelName) — [dominant signal label]"`
- Example: `"Tier 3 (Sonnet) — code generation detected"`
- Signal display names: code complexity → "code generation detected"; math/reasoning → "multi-step reasoning detected"; query length → "long query detected"; conversational → "conversational query"; sensitive domain → "sensitive domain — elevated tier"; ambiguity → "complex multi-part query"
- Footer renders in a secondary text color (system secondary label) below the response body.
- Token count also shown in the footer: `"Tier 3 (Sonnet) — code generation detected · ~1,240 tokens"`

**FR-024 — Dynamic Re-evaluation**: The `ModelRouter` shall re-classify every turn. Routing execution order per query:
1. Memory retrieval (≤ 50ms) — retrieval result informs Memory Needs signal
2. Heuristic scoring across all signals including Memory Needs
3. Tier selection with hysteresis (see FR-028)
4. Dispatch to configured backend

**FR-025 — History Continuity on Tier Jump**: Conversation history is preserved and converted to the target provider's message format on every tier change. On a **downward** jump (e.g., Sonnet → Haiku or on-device), if accumulated history exceeds the target model's context window:
- The on-device Foundation Model (Tier 1) is invoked in a separate session to produce a compressed summary of the oldest turns, capped at 20% of the target model's context window.
- The summary replaces the raw turns it covers; the most recent 3 turns are always kept verbatim.
- The user sees a subtle "History compressed for [Model]" indicator in the response footer.
- If compression itself fails (on-device model unavailable), truncate from oldest turns as a hard fallback.

**Compression execution order (conditional chain):**
1. If on-device FoundationModels is available: use Tier 1 to summarize oldest turns into a ≤200-token compressed context block.
2. If on-device FoundationModels is unavailable (FR-010 conditions): truncate oldest turns directly until history fits the target context window. Most recent 3 turns are always preserved verbatim.
3. A `"History compressed"` indicator is shown in the overlay footer regardless of which path was taken.

**FR-026 — Connectivity Warning**: When a query requires a cloud tier and `NWPathMonitor` reports no connectivity, the UI shall immediately (before any network attempt) present a non-blocking alert with two actions:
- **Use Tier 1 now** — route immediately to on-device model.
- **Queue for when online** — store the query in the encrypted memory store's `offline_queue` table; dispatch automatically when connectivity resumes. Queue is bounded to 20 pending queries. If the app is closed while queries are queued, they are dispatched on next launch.

**Stale context handling**: If queued queries are dispatched on a subsequent app launch (after session expiry), they are dispatched without their original session context. The system prompt for dispatched offline queries omits conversation history (memory injection still applies). A prefix note is prepended to the response: `[Sent while offline — no conversation context]`.

**FR-032 — API Auth and Rate Limit Failure Handling**

**401 Authentication Failure (mid-stream or at request start):**
- Any streamed partial response is retained and displayed as-is.
- An inline error badge is appended after the last token: `⚠ Request stopped — authentication failed. Check API key in Settings.`
- Do NOT retry on a different tier for 401. Auth failure indicates misconfiguration, not capability mismatch.
- A persistent Settings-banner also appears below the overlay input field until the key is corrected.

**429 Rate Limit:**
- Retain partial response.
- Append inline: `⚠ Rate limited — retrying in Xs` (X = `Retry-After` header value, or 10s if absent).
- Perform a single automatic retry after the delay.
- If the retry also 429s: show `⚠ Rate limit — try again later` and do not retry again.

**5xx Server Error:**
- Retain partial response.
- Append: `⚠ Provider error — response may be incomplete.`
- No automatic retry for 5xx.

**FR-033 — Unified Error Presentation Model**

All runtime errors are displayed **inline in the overlay response area**. No modal dialogs, alerts, or sheets for runtime errors.

| Category | Inline Message |
|----------|---------------|
| Auth failure (401) | `⚠ Authentication failed — check API key in Settings` |
| Rate limit (429) | `⚠ Rate limited — retrying in Xs` |
| Server error (5xx) | `⚠ Provider error — response incomplete` |
| Network offline | `⚠ No internet connection — query queued` |
| Tier 1 unavailable | Shown as one-time dismissible banner only (see FR-010) |
| Context overflow | `⚠ Query too long for selected tier — history compressed` |
| Offline queue full | `⚠ Offline queue full (20/20) — send when connected` |
| Offline queue dispatch (no context) | `[Sent while offline — no conversation context]` |

`ContextInjector` must handle a nil/empty session explicitly — offline queue dispatch at next launch has no session context. This is not an error condition; it is an expected code path that produces the above inline prefix rather than an error message.

- Error text renders in system red (`Color.red.opacity(0.85)`) prefixed with `⚠`.
- Runtime errors (inline) are non-dismissible — they persist until the next query replaces them.
- Configuration errors (bad API key, missing Accessibility permission) render as a persistent banner **below** the input field until resolved.
- No modal interruptions to the query flow under any error condition.

**FR-034 — Cold-Start and Overlay Responsiveness**

- The overlay `NSPanel` MUST be pre-warmed at app launch (created but hidden). First invocation via hotkey shows the overlay in under 100ms.
- Context injection (memory retrieval) is **asynchronous and non-blocking**. The overlay displays immediately on hotkey press. Memory retrieval and injection happen in the background.
- If memory retrieval completes before the first token is dispatched to the model, the retrieved context is included in the system prompt. If retrieval does not complete in time, the query proceeds without injected context for that turn only.
- VecturaKit index rebuild at launch is **deferred until the first memory retrieval query** (lazy initialization). Launch time is not affected by index size.
- Apple FoundationModels Tier 1 context window working constant: **2,048 tokens** (empirical measurement required in sprint 1 — see `tier1MaxContextTokens` in `ContextInjector.swift`, annotated `// EMPIRICAL: verify in sprint 1`).

**FR-027 — Battery-Aware Routing**: When macOS Low Power Mode is active or battery level is below 10%:
- Queries that would route to Tier 1 **and** have a network connection available are candidates for cloud offload — extended Neural Engine inference drains battery faster than a fast cloud round-trip for mid-complexity queries.
- The threshold for Tier 1 → cloud offload is tightened: queries scoring above 0.15 (vs. the normal 0.25 boundary) are escalated to Tier 2.
- Trivial Tier 1 queries (score ≤ 0.15) still run on-device — the overhead of a network call exceeds the on-device cost for very short queries.
- When **offline** in low battery mode, all queries run on Tier 1 regardless of score — no network means no choice.
- This behaviour can be disabled in Settings → Routing → Battery-Aware Routing.

**FR-028 — Tier Step-Down Hysteresis**: To prevent tier-bouncing mid-conversation:
- **Stepping up** is immediate: a single turn scoring above a tier boundary escalates immediately.
- **Stepping down** requires 3 consecutive turns scoring below the current tier's lower boundary before the tier decreases.
- The hysteresis count resets to 0 on any upward step or manual override.
- The turn counter used for hysteresis is session-scoped and does not persist across sessions.

### 1.3 Multi-Provider Model Support


**FR-PROV-001**: The user may assign any supported model to any tier slot (Tier 2, 3, or 4) via Settings. Tier 1 is always the Apple on-device model when available — it is not user-replaceable but may be disabled.

**FR-PROV-002**: Supported provider types and their integration mechanism via AnyLanguageModel:

| Provider | Integration | Example Models |
|----------|-------------|---------------|
| Anthropic | `AnthropicBackend` | claude-opus-4-6, claude-sonnet-4-6, claude-haiku-4-5-20251001 |
| OpenAI | `OpenAIBackend` | gpt-4o, gpt-4o-mini, o3, o1 |
| Google Gemini | `GeminiBackend` | gemini-2.5-pro, gemini-2.0-flash |
| OpenAI-compatible endpoint | `OpenAICompatibleBackend(baseURL:)` | Any model served via OpenAI-format API |
| Local / Ollama | `OpenAICompatibleBackend(baseURL: "http://localhost:11434/v1")` | llama3, mistral, phi-4, any Ollama model |
| Local / LM Studio | `OpenAICompatibleBackend(baseURL: "http://localhost:1234/v1")` | Any GGUF model loaded in LM Studio |
| Mistral AI | `OpenAICompatibleBackend` (Mistral API) | mistral-large, codestral |
| Groq | `OpenAICompatibleBackend` (Groq API) | llama-3.3-70b, gemma2-9b |
| xAI / Grok | `OpenAICompatibleBackend` (xAI API) | grok-3, grok-3-mini |
| Perplexity | `OpenAICompatibleBackend` (Perplexity API) | sonar-pro, sonar-reasoning |

**FR-PROV-003**: API key management:
- One Keychain entry per provider, keyed by provider name + bundle ID
- Keys stored using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
- Keys validated on entry (test call to provider's models list or a minimal completion)
- Providers with no API key and no active tier assignment are shown as "not configured" but not removed

**FR-PROV-004**: Local/Ollama models require no API key. The base URL (`http://localhost:11434/v1` for Ollama) is configurable. The app detects whether the local endpoint is reachable via a health check before dispatching.

**FR-PROV-005**: OpenAI-compatible custom endpoint support: user can enter any base URL + optional API key. This covers self-hosted models (vLLM, llama.cpp server, LM Studio, Ollama, Together AI, Fireworks AI, etc.) without requiring first-class provider support for each.

**FR-PROV-006**: Model selection within a provider:
- For Anthropic and OpenAI: app ships a curated static list of current models, user-selectable from a picker.
- For Gemini: static curated list.
- For OpenAI-compatible endpoints: user enters the model ID string manually (the endpoint knows its models; the app does not need to enumerate them).
- For Ollama: app queries `GET /api/tags` on the configured Ollama base URL and displays locally installed models dynamically.

**FR-PROV-007**: Tier assignment is model-only — the routing heuristic scores are unchanged regardless of which model occupies a tier. The router routes to Tier N; which model responds is determined by the tier's current configuration. This separation ensures routing quality is independent of model availability.

**FR-PROV-008**: If the model assigned to a tier is unavailable (provider unreachable, API key invalid, Ollama not running), the fallback chain escalates to the next higher tier as defined in FR-011. The user is notified in the response footer: "Tier 2 unavailable — used Tier 3 (claude-sonnet-4-6)."

**FR-PROV-009**: The model name and provider are always shown in the response footer: "Answered by GPT-4o (OpenAI) · Tier 3".

**FR-PROV-010**: Context window awareness — the app maintains a static lookup table of known context window sizes per model (e.g., GPT-4o: 128k, claude-opus-4-6: 200k, llama3:8b via Ollama: 8k). For custom/unknown models, the user can set the context window limit in Settings. This value is used by the context injection and conversation history truncation logic.

### 1.4 Settings and Configuration

**FR-019**: Settings interface organized into tabs:
- **Models** — tier assignments, provider configuration, API keys (see FR-PROV-*)
- **Routing** — threshold tuning, tier preferences
- **Conversation** — session persistence, context limits
- **Shortcuts** — keyboard shortcut customization
- **Appearance** — UI compact/expanded mode, opacity, position
- **Memory** — memory enable/disable, privacy, audit log
- **Email** — Gmail integration (v2 placeholder — tab visible but inactive in v1, shows "Gmail integration coming in v2")
- **Privacy** — query logging opt-in

**FR-020**: All API keys stored exclusively in macOS Keychain — never in plain text files or user defaults.

**FR-021**: Validate each API key on entry via a lightweight test call; show provider name, key validity status, and last-validated timestamp in the Models settings tab.

**FR-022**: Models settings tab layout:

```
┌─ Tier Configuration ──────────────────────────────────────┐
│  Tier 1  [Apple Intelligence — on-device]      [Disable]  │
│  Tier 2  [Provider ▾] [Model ▾]               [Test Key]  │
│  Tier 3  [Provider ▾] [Model ▾]               [Test Key]  │
│  Tier 4  [Provider ▾] [Model ▾]               [Test Key]  │
└───────────────────────────────────────────────────────────┘
┌─ API Keys ────────────────────────────────────────────────┐
│  Anthropic    [••••••••••••••]  ✓ Valid                   │
│  OpenAI       [not configured]  [Add Key]                 │
│  Google       [not configured]  [Add Key]                 │
│  xAI          [not configured]  [Add Key]                 │
│  Groq         [not configured]  [Add Key]                 │
│  Perplexity   [not configured]  [Add Key]                 │
│  Custom       [Base URL ____]   [API Key ____]  [Add]     │
└───────────────────────────────────────────────────────────┘
┌─ Local Models ────────────────────────────────────────────┐
│  Ollama       [localhost:11434]  ● Running  [Refresh]     │
│               llama3:8b, mistral:7b, phi4 (3 installed)   │
│  LM Studio    [localhost:1234]   ○ Not running            │
└───────────────────────────────────────────────────────────┘
```

**FR-023**: Changing a tier's model mid-session takes effect on the next query, not the current one. The active session is not interrupted.

---

## 2. Non-Functional Requirements

### 2.1 Performance

| Metric | Target |
|--------|--------|
| Tier 1 time-to-first-token | < 300ms |
| Tier 2 time-to-first-token | < 1s |
| Tier 3 time-to-first-token | < 2s |
| Tier 4 time-to-first-token | < 4s |
| Overlay appearance after shortcut | < 100ms |
| Routing classification decision | < 5ms |
| Idle memory footprint | < 50MB RSS |

### 2.2 Reliability

- Handle API timeouts with user-friendly error + retry option (default 30s timeout)
- Retry transient network errors up to 3× with exponential backoff
- Never crash due to API error or malformed response
- Remain functional for on-device queries when offline

### 2.3 Security & Privacy

- All Anthropic API communication over TLS 1.2+
- No query content transmitted to any third-party other than Anthropic (Claude tiers) or Apple (on-device)
- Local logs stored in `~/Library/Application Support/<BundleID>/` (no sandbox required)
- Entitlements as needed (network, Keychain, Apple Intelligence, Accessibility for `CGEventTap`)
- Respect macOS privacy controls (TCC prompts for Contacts, Calendar, etc. still apply)

### 2.4 Compatibility

| macOS Version | Functionality |
|---------------|---------------|
| macOS 26+ | Full four-tier operation |
| macOS 15 (Sequoia)+ | Three-tier operation (Tiers 2–4, graceful Tier 1 degradation) |

- Personal use — no App Store distribution, no sandbox required
- Unsigned or ad-hoc signed `.app` is sufficient; GateKeeper can be bypassed via System Settings → Privacy & Security
- Not sandboxed: use `CGEventTap` for global hotkey (more reliable than sandboxed alternatives), full filesystem access as needed

### 2.5 Accessibility

- Full VoiceOver support
- Descriptive accessibility labels on all interactive elements
- Respect macOS Reduce Motion preference
- Support Dynamic Type / Large Text settings

---

## 3. Routing Logic

### 3.1 Tier Score Bands (Default)

| Score Range | Tier | Description |
|-------------|------|-------------|
| 0.00 – 0.25 | Tier 1 (On-Device) | Simple, fast, private |
| 0.26 – 0.50 | Tier 2 (Haiku) | Moderate complexity |
| 0.51 – 0.75 | Tier 3 (Sonnet) | Complex reasoning |
| 0.76 – 1.00 | Tier 4 (Opus) | Maximum capability |

Scores within 0.03 of a tier boundary default to the **higher-capability tier**.

**FR-030 — Heuristic Scoring Formula**

The routing score is computed as a weighted linear combination of six signal dimensions:

| Signal | Weight | Behavior |
|--------|--------|----------|
| Code complexity | 0.30 | Additive |
| Math / reasoning depth | 0.20 | Additive |
| Query length (token count) | 0.15 | Additive |
| Conversational register | 0.15 | Subtractive (lowers score) |
| Sensitive domain detection | 0.10 | Applies tier floor (Tier 3 minimum) rather than additive |
| Ambiguity / multi-hop | 0.10 | Additive |

```
score = clamp(Σ(weight_i × normalizedSignal_i), 0.0, 1.0)
```

- Signal detection rules (code presence = backtick fences, `func/class/def/import` keywords; reasoning depth = causal connectors "because/therefore/compare/analyze/design" + question chains; domain markers = medical/legal/financial keyword set).
- The `sensitiveData` signal does not contribute linearly — it sets a hard tier floor at Tier 3 minimum. If this signal fires, score is raised to at least 0.51 before band lookup.
- Weights are named constants (`RouterWeights` struct) tunable via developer defaults key `com.foundationmodelrouter.devWeights`. Default values must not be changed without a comment explaining the change.
- The **dominant signal** is the dimension with the highest absolute contribution to the final score. Ties broken by priority: code > math > conversational > length > sensitive > ambiguity. The dominant signal is stored in `RoutingDecision.dominantSignal` and used for the routing explanation footer.

### 3.2 Tier 1 — "Simple / Factual / Short"

Characteristics:
- Query < ~50 tokens
- Factual recall, definitions, unit conversions, basic arithmetic, yes/no, short translations
- Expected response < 150 tokens
- No domain specialization, multi-step reasoning, or code generation
- Self-contained (no prior context dependency)

**Examples**: "What year was the Eiffel Tower built?", "Convert 72°F to Celsius", "What does 'ephemeral' mean?"

### 3.3 Tier 2 — "Moderate / Contextual / Short-Form"

Characteristics:
- Query ~50–200 tokens
- Short-form writing, simple summarization, basic Q&A, simple email drafting, code explanation
- Expected response 150–500 tokens
- Mild domain terminology; limited context dependency

**Examples**: "Summarize this paragraph in two sentences", "Draft a short reply to decline a meeting", "What are pros and cons of remote work?"

### 3.4 Tier 3 — "Complex / Reasoning / Medium-Form"

Characteristics:
- Query ~200–800 tokens
- Multi-step reasoning, comparative analysis, code generation, structured docs, research synthesis
- Expected response 500–2000 tokens
- Technical/professional domain markers; context-dependent

**Examples**: "Compare REST vs GraphQL tradeoffs for a high-traffic API", "Write a thread-safe Swift class for local SQLite caching"

### 3.5 Tier 4 — "Expert / Nuanced / Long-Form"

Characteristics:
- Query > ~800 tokens, or references large prior context
- Nuanced judgment, complex creative writing, expert-domain reasoning, comprehensive system design
- Expected response > 2000 tokens, or quality is critical
- High-stakes domain signals (legal, medical, financial, safety-critical)
- Cross-domain integration; deep context dependency

**Examples**: "Review this contract clause for liability issues", "Design data architecture for a multi-tenant healthcare SaaS platform"

### 3.6 Hard Override Rules

| Condition | Forced Tier |
|-----------|-------------|
| User manually selected a tier | User selection |
| On-device model unavailable | Tier 2 minimum |
| No network connectivity | Tier 1 only |
| Pasted document > 4000 characters | Tier 3 minimum |
| Safety-sensitive domain (medical/legal/financial) | Tier 3 minimum floor (scoring may push to Tier 4; the hard override sets a floor, not a ceiling) |
| User preference "Always use on-device" | Tier 1 |

### 3.7 Key Type Definitions

**`RoutingDecision` struct** — produced by `ModelRouter` on every query, consumed by `ContextInjector`, overlay footer (FR-031), correction loop (FR-UI-037), and routing log (FR-017):

```swift
// Routing/RoutingDecision.swift
struct RoutingDecision {
    let selectedTier: Int              // 1, 2, 3, or 4
    let score: Float                   // 0.0–1.0 composite heuristic score
    let dominantSignal: DominantSignal // highest absolute-contribution signal
    let signals: [String: Float]       // signal name → normalized contribution (0.0–1.0)
    let isManualOverride: Bool         // true if user explicitly selected the tier
    let memoriesInjected: Int          // count of memories injected (0 if none or skipped)
    let timestamp: Date
}
```

**`DominantSignal` enum** — maps to the display strings in FR-031; stored in correction log and `RoutingDecision.dominantSignal`:

```swift
// Routing/RoutingDecision.swift
enum DominantSignal: String, Codable {
    case code           // display: "code generation detected"
    case math           // display: "multi-step reasoning detected"
    case length         // display: "long query detected"
    case conversational // display: "conversational query"
    case sensitive      // display: "sensitive domain — elevated tier"
    case ambiguity      // display: "complex multi-part query"
    case memory         // display: "memory-rich context detected"
    case manual         // display: "manually selected" (isManualOverride = true)
}
```

---

## 4. Architecture

### 4.1 Process & Window Model

- Runs as a persistent background process (`LSUIElement = YES`, no Dock icon)
- Menu bar icon as primary persistent UI anchor
- Single floating `NSPanel` with states: Hidden → Compact Input → Expanded Response → Settings
- **Source**: Fork Sidekick's `NSPanel` overlay, window controller, and SwiftUI hosting architecture. Adapt rather than rewrite.

### 4.2 Concurrency

- Swift structured concurrency (`async/await`, `AsyncStream`) throughout — no completion handlers or Combine for model interactions
- Both Apple FoundationModel and Anthropic responses consumed as `AsyncSequence` streams via AnyLanguageModel
- Routing engine implemented as a Swift `actor` for thread-safe state

### 4.3 Model Abstraction — AnyLanguageModel

- **Library**: `AnyLanguageModel` Swift Package (https://github.com/mattt/AnyLanguageModel)
- Replaces the custom `ModelTierProtocol` and hand-rolled `AnthropicClient` SSE implementation
- Each tier is a backend conforming to `AnyLanguageModel`'s unified protocol:
  - Tier 1 → `FoundationModelsBackend` (Apple Intelligence, on-device)
  - Tier 2 → `AnthropicBackend(model: "claude-haiku-4-5-20251001")`
  - Tier 3 → `AnthropicBackend(model: "claude-sonnet-4-6")`
  - Tier 4 → `AnthropicBackend(model: "claude-opus-4-6")`
- `ModelRouter` selects the appropriate backend; all inference goes through the unified protocol
- Streaming, tool calling, and structured output (`@Generable`) provided by the library

### 4.3a — TierBackend Adapter Protocol (Architectural Requirement)
- All Tier 2/3/4 backends MUST conform to the `TierBackend` protocol, which extends the `AnyLanguageModel` protocol.
- Tier 1 wraps Apple `FoundationModels.LanguageModelSession` in a conforming `FoundationModelTierOneBackend` adapter.
- No tier-specific or provider-specific API call code exists outside of adapter implementations.
- `ProviderRegistry` maps tier slots (2/3/4) to `TierBackend` instances.
- `ModelRouter` holds no provider-specific code.
- `TierBackend` interface:
  ```swift
  protocol TierBackend: LanguageModel {
      var tierSlot: Int { get }          // 1, 2, 3, or 4
      var providerID: ProviderID { get }
      var modelID: String { get }
      var contextWindowTokens: Int { get }
  }
  ```
- Concrete adapters: `AnthropicTierBackend`, `OpenAITierBackend`, `GeminiTierBackend`, `OllamaTierBackend`, `LMStudioTierBackend`, `OpenAICompatibleTierBackend`, `FoundationModelTierOneBackend`.
- AnyLanguageModel package MUST be pinned to an exact commit hash in `Package.resolved` at project setup. Minor version upgrades require diff review before applying.

### 4.4 Vector Search — VecturaKit

- **Library**: `VecturaKit` Swift Package (https://github.com/rryam/VecturaKit)
- Provides MLX-accelerated hybrid BM25+vector search, directly importable, zero Python
- **Usage**: In-memory vector index rebuilt from the encrypted GRDB store at launch. Fast cosine similarity at query time.
- Does **not** replace GRDB + SQLCipher — VecturaKit has no encryption. Persistent encrypted storage remains in GRDB + SQLCipher; VecturaKit is the runtime search layer.

### 4.5 State Management

- Single `@Observable AppState` object as source of truth for session, routing decision, response, and errors
- Conversation session modeled as a value type (`struct`) for safe serialization and testing

### 4.6 Security

- Anthropic API key stored in macOS Keychain (Security framework)
- Memory encryption key stored separately in Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`)
- Query content not written to any log by default; routing metadata may be logged without content
- User opt-in required for local session history persistence

### 4.7 Critical Implementation Files

| File | Source | Role |
|------|--------|------|
| `Routing/ModelRouter.swift` | Custom | Core routing actor — heuristic scoring, tier selection |
| `UI/OverlayWindowController.swift` | Fork from Sidekick | NSPanel subclass, hotkey registration, window lifecycle |
| `State/AppState.swift` | Custom (extend Sidekick) | Central @Observable state object |
| `Memory/MemoryStore.swift` | Custom | GRDB+SQLCipher encrypted persistence layer |
| `Memory/MemoryExtractor.swift` | Custom | Heuristic pre-filter + FoundationModels extraction pass |
| `Email/GmailFetcher.swift` | Custom | Gmail REST API client + OAuth |
| `Email/EmailMemoryExtractor.swift` | Custom | Per-category extraction via FoundationModels |

**Provided by libraries (not implemented):**

| Capability | Library |
|-----------|---------|
| Anthropic streaming API | AnyLanguageModel `AnthropicBackend` |
| OpenAI streaming API | AnyLanguageModel `OpenAIBackend` |
| Google Gemini API | AnyLanguageModel `GeminiBackend` |
| OpenAI-compatible endpoints (Ollama, Groq, xAI, LM Studio, etc.) | AnyLanguageModel `OpenAICompatibleBackend` |
| Apple FoundationModel inference | AnyLanguageModel `FoundationModelsBackend` |
| Vector similarity search | VecturaKit |
| Overlay window scaffolding | Sidekick (forked) |

**Additional custom component for multi-provider:**

| File | Role |
|------|------|
| `Providers/ProviderRegistry.swift` | In-memory registry of configured providers; maps tier → `AnyLanguageModel` backend; reads/writes API keys from Keychain; checks Ollama health |
| `Providers/ModelCatalog.swift` | Static model lists for Anthropic, OpenAI, Gemini; context window sizes; model capability tags used by routing heuristics |
| `UI/ModelsSettingsView.swift` | Tier assignment pickers, API key fields, Ollama model list, custom endpoint form |

### 4.8 ContextSourceProtocol — v3 Extension Seam

To avoid ad-hoc per-source integration in v3, all external context sources (Gmail in v2, Calendar/iMessage/Notes/Contacts in v3) shall conform to a `ContextSourceProtocol` defined in v1:

```swift
protocol ContextSourceProtocol {
    var sourceID: SourceType { get }
    var displayName: String { get }
    var requiresPermission: Bool { get }
    func fetchItems() async throws -> [RawSourceItem]
    func classify(_ item: RawSourceItem) -> SourceCategory
    func extract(_ item: RawSourceItem) async throws -> [MemoryRecord]
    var syncCadence: SyncCadence { get }  // .manual / .periodic(interval:) / .push
}
```

- v1 ships with zero conforming implementations (no external sources in v1).
- v2's Gmail pipeline (`GmailFetcher`, `EmailClassifier`, `EmailMemoryExtractor`, `EmailScanCoordinator`) is refactored as a single `GmailContextSource: ContextSourceProtocol` conformance.
- v3 adds `CalendarContextSource`, `iMessageContextSource`, `NotesContextSource`, etc. as additional conformances.
- `ContextSourceProtocol` is defined in v1 even though unused — it costs nothing and prevents v2 from introducing a Gmail-specific architecture that must be restructured for v3.

---

## 5. UI/UX Requirements

### 5.1 Invocation & Dismissal

- Global keyboard shortcut (default: Option+Space, user-configurable)
- Overlay centered horizontally, positioned in upper-third of primary display (Spotlight convention)
- Dismissed via Escape, click-outside, or after viewing response
- Returns focus to previously active application on dismissal
- Works across all Spaces and fullscreen apps

### 5.2 Visual Design

- Frosted glass / vibrancy background (`NSVisualEffectView`)
- No title bar, no traffic lights, no resize handles
- Rounded pill/rectangle, default corner radius 16pt, subtle shadow
- Automatic Light/Dark mode support
- SF Pro system font; 14–15pt body (configurable)
- Subtle processing animation (pulsing border or minimal spinner — not disruptive)
- Tier badge: small color-coded indicator below input field
- Overlay height animates smoothly as response streams in
- Fixed width: 640pt default (480–900pt configurable)

### 5.3 Input Field

- Multi-line text field, starts as single line, expands up to 4 lines before scrolling
- Placeholder text: "Ask anything..."
- Return to submit; Shift+Return for newline
- Auto-focused on overlay appearance
- Small routing mode indicator adjacent to field (Automatic / tier name)

### 5.4 Response Display

- Displayed below input field in a scrollable area (max height: 60% of screen, configurable)
- Full Markdown rendering: bold, italic, code blocks (SF Mono), lists, headers
- Selectable + copyable text
- "Copy all" button for one-click full-response copy
- Footer: "Answered by Apple Intelligence" / "Answered by Claude Haiku" / etc.
- Streaming indicator (blinking cursor or trailing ellipsis) while in progress

### 5.5 Routing Transparency

- "Why this model?" tooltip/popover showing routing rationale
- Tap tier badge to open tier picker popover and re-run with different tier
- Re-run clearly indicates manual override of automatic routing

**FR-UI-037 — Tier Correction Loop**

- Every response footer contains a compact tappable tier label: `Tier N ▾` (the existing tier badge made interactive with a chevron affordance).
- Tapping opens a small popover showing: current tier label + model name, re-run options for all configured tiers (grayed-out if unavailable), and a "Why this tier?" info link (triggers routing explanation, supplementing FR-018/FR-031).
- When the user selects a different tier and re-runs the query (manual correction), the routing event is written to a local correction log entry: `{ queryHash: SHA256(queryText), autoTier, selectedTier, dominantSignal, score, timestamp }`. Query content is **not** logged — only the SHA-256 hash (non-reversible, never transmitted off-device).
- The correction log is retained for **30 days** rolling, stored as a `correction_log` GRDB table in the same `memory.db` SQLCipher database (no separate file). It is **never transmitted** to any external service. Entries older than 30 days are pruned by `MemoryLifecycleManager` during its daily maintenance sweep.
- Settings → Routing → Advanced → Weight Tuning surfaces aggregate correction patterns from the log (e.g., "Tier 3 was manually downgraded to Tier 2 on 7 of 23 code-detection queries"). The user may review these patterns and manually adjust the named weight constants in `RouterWeights` from this panel. Any applied change is annotated with a comment per the FR-030 naming convention.
- **Automatic weight adjustment from the correction log is out of scope.** Weight tuning is always a manual, user-initiated action. Automated feedback loops are deferred to v3 or later.

### 5.6 Multi-Turn Conversation

- Scroll up above input to see prior turns in thread view
- Each turn shows: user query, model response, tier used, visual separator
- "New conversation" button (Cmd+N) clears session and resets overlay

### 5.7 Sync Status Indicator

**FR-UI-035 — Gmail Sync Status Dot** *(v2+; not rendered in v1)*

- A small status dot is displayed in the bottom-right corner of the overlay when Gmail integration is enabled (v2+):

| State | Appearance | Meaning |
|-------|-----------|---------|
| Current | `●` green | Last sync < 2× polling interval ago |
| Delayed / Paused | `●` amber | Last sync > 2× polling interval, or sync paused (low battery / Private Session) |
| Error | `●` red | Gmail auth failure, token expired, or connectivity failure |
| Disabled | *(no dot)* | Gmail integration not enabled |

- The dot is **non-interactive at rest** (no hover state, no tooltip unless VoiceOver is active).
- **Tapping/clicking** the dot opens Settings → Email, showing: last sync timestamp, current status detail (e.g., "Paused — Low Power Mode"), and the manual "Sync Now" button.
- A **badge count** overlays the dot when unreviewed memory conflicts exist (`FR-MEM-010 conflictPending` count > 0). The badge shows the integer count and disappears when the "Needs Review" queue is empty. The badge and the connectivity dot are independent — the badge may be present regardless of dot color.
- In v1, this dot element is not rendered. The slot is reserved in the overlay layout to avoid a layout shift when v2 activates it.

---

## 6. API Integration

### 6.1 Anthropic Claude API

- Endpoint: `POST /v1/messages`
- Streaming via server-sent events (SSE) for all Claude calls
- Model identifiers:
  - Tier 2: `claude-haiku-4-5-20251001`
  - Tier 3: `claude-sonnet-4-6`
  - Tier 4: `claude-opus-4-6`
- Conversation history passed as `messages` array (alternating user/assistant turns)
- Default `max_tokens` per tier: Haiku 1024 / Sonnet 2048 / Opus 4096 (configurable)
- System prompt instructs Markdown formatting and tier-appropriate verbosity
- `anthropic-version` header required on all requests
- Parse `content_block_delta` / `text_delta` events for streaming display
- Custom `User-Agent` header identifying app name and version
- Error handling: 401 (bad key), 429 (rate limit, respect `retry-after`), 500/529 (overloaded), timeout

### 6.2 Apple FoundationModel Framework (Tier 1)

- Check Apple Intelligence availability at launch and at query time before dispatching
- Create `LanguageModelSession` as long-lived object (not per-query) for framework optimizations
- Use framework's streaming response API for consistency with Claude tiers
- Fallback to Tier 2 + notify user if on-device model becomes unavailable mid-session
- Truncate oldest history turns when approaching context window limit

### 6.3 Network & Transport

- `URLSession` with connection timeout 10s, response timeout 30s (configurable)
- Cancel active `URLSessionDataTask` on user query cancellation
- Detect offline status via `NWPathMonitor` before attempting API calls
- No response caching (`URLRequest.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData`)

---

## Memory System Requirements

> Secure, on-device persistent contextual memory that enriches future queries with personal context extracted from past conversations.

### M1. Memory Data Model

**FR-MEM-001**: Classify every memory into one of the following kinds:

| Kind | Description | Example |
|------|-------------|---------|
| `fact` | Stable attribute of user or related entity | "User is left-handed" |
| `preference` | Expressed like, dislike, or habitual choice | "User prefers dark roast coffee" |
| `possession` | Physical or digital asset owned | "User owns a 2019 Ford F-150" |
| `relationship` | Social connection (named or role-based) | "User's wife is named Sarah" |
| `episodic` | Specific past event with temporal anchoring | "Wife received pearl earrings for Valentine's Day 2024" |
| `goal` | Declared intention or ongoing project | "User is training for a marathon in April" |
| `constraint` | Hard limitation (health, dietary, legal, etc.) | "User is gluten-free" |
| `context` | Transient environmental context (7-day default expiry) | "User is currently in Austin for a work trip" |

**FR-MEM-002**: Each `MemoryRecord` stores:
`id` (UUID), `kind`, **`state: MemoryState`** (see FR-MEM-011), `subject`, `predicate`, `object`, `canonicalStatement` (human-readable), `rawSourceText` (original utterance, for audit), `confidence` (0.0–1.0), `embedding` ([Float32]), `createdAt`, `updatedAt`, `lastAccessedAt`, `accessCount`, `sourceSessionId`, `expiresAt?`, ~~`isSuppressed: Bool`~~ — replaced by `state: MemoryState` (see FR-MEM-011), `isUserVerified`, `tags`, `mergedFromIds`, `sourceType: SourceType`.

> **v1/v2 seam**: `SourceType` enum is defined in v1 with two cases: `.conversation(sessionId: UUID)` and `.manual`. v2 adds `.email(EmailSourceMetadata)`. All v1 records are `.conversation` or `.manual`. Schema migration is additive (nullable column, default `.conversation`). Email-specific nullable columns (`emailSourceId`, `emailThreadId`, `emailSenderAddress`, `emailCategory`, `emailReceivedDate`) are included in the v1 GRDB schema as `NULL`-defaulting columns to avoid a destructive migration in v2.

**Key type definitions for M1 fields:**

```swift
// Models/MemoryState.swift
/// State machine for MemoryRecord lifecycle (FR-MEM-011).
/// Stored as a TEXT column in GRDB — raw values are stable and must not be renamed.
enum MemoryState: String, Codable, DatabaseValueConvertible {
    case active     = "active"      // default; fully live
    case historical = "historical"  // TTL expired; recency weight capped
    case suppressed = "suppressed"  // user-hidden; excluded from all retrieval
}

// Models/SourceType.swift
/// Discriminator for where a MemoryRecord was extracted from.
/// Stored as a TEXT column ("conversation" | "manual" | "email").
/// Associated data lives in dedicated nullable columns, NOT as an encoded blob,
/// to keep GRDB row mapping flat and SQL queries simple.
enum SourceType: String, Codable, DatabaseValueConvertible {
    case conversation = "conversation"  // sourceSessionId column holds the session UUID
    case manual       = "manual"        // user-created via explicit command; no extra columns
    case email        = "email"         // [v2] email-specific columns populated; nil in v1
}

// Models/EmailSourceMetadata.swift  ← v2 STUB — defined in v1 to establish the seam
/// Convenience aggregate of email provenance columns from a MemoryRecord.
/// NOT stored as a single JSON blob — fields map 1:1 to MemoryRecord's
/// nullable email columns declared in the v1 GRDB schema.
/// All properties are nil for records with sourceType != .email.
struct EmailSourceMetadata: Codable {
    let emailSourceId: String       // Gmail message ID
    let emailThreadId: String       // Gmail thread ID
    let emailSenderAddress: String  // from: header
    let emailSenderName: String?    // display name (nil if absent)
    let emailSubjectLine: String    // subject line after PII redaction pass
    let emailReceivedDate: Date
    let emailCategory: String       // EmailCategory raw value (receipt, travel_confirmation, etc.)
}
```

**FR-MEM-003**: An `Entity` table normalizes subjects: canonical name, aliases (e.g., "my wife" → "Sarah"), and entity type (`self`, `person`, `vehicle`, `pet`, `organization`, `place`, `object`).

**FR-MEM-004**: A `schema_version` metadata table supports forward-compatible migrations without data loss.

---

### M2. Memory Extraction

**FR-EXT-001**: Extraction occurs asynchronously after every completed response — never blocking the response stream.

**FR-EXT-002**: Two-stage pipeline:

**Stage 1 — Heuristic Pre-filter (< 5ms, synchronous)** — scans for extraction signals:
- Possessive constructions ("my car", "I have", "I own")
- Preference markers ("I prefer", "I always", "I never eat")
- Family/relationship markers ("my wife", "my son")
- Dietary/health markers ("I'm allergic", "I'm vegetarian")
- Past-event markers ("last year", "for her birthday", "I bought")
- Explicit commands ("Remember that...")
- First-person declarations ("I am a", "I work at", "I live in")
- If no signals detected → skip extraction for this turn (no model call, no disk write)

**Stage 2 — On-Device LLM Extraction (async, fire-and-forget)** — Apple FoundationModel (Tier 1) with a dedicated extraction prompt outputs structured JSON candidates. Candidates with `confidence < 0.5` are discarded. Malformed JSON is silently discarded.

**FR-EXT-003**: On macOS 15 (no FoundationModel framework), Stage 2 degrades to `NSLinguisticTagger` + regex pattern matching (lower fidelity, fully on-device).

**FR-EXT-004**: Extraction uses a separate `LanguageModelSession` — never the user-facing response session.

**FR-EXT-005**: Explicit memory commands bypass the pre-filter:

| Command | Action |
|---------|--------|
| "Remember that [X]" | Immediate `MemoryRecord`, `confidence = 1.0`, `isUserVerified = true` |
| "Forget that [X]" | Suppress/delete most semantically similar record |
| "What do you remember about [X]?" | Surface retrieval results directly in response (no model call) |
| "Update your memory: [X]" | New record flagged as correction; triggers deduplication |

**FR-DEV-001 — Extraction Throttling and QoS**

- The memory extraction pipeline (Stage 2 LLM pass) runs at `.background` QoS (`Task(priority: .background)`). Extraction is always lower priority than the user-facing response session — QoS is **never** elevated regardless of queue depth or memory pressure.
- A maximum of **one** concurrent on-device extraction `LanguageModelSession` is allowed at any time. If a second extraction pass is triggered while one is already running, the new pass is enqueued. The queue is bounded to **5 pending extraction requests**; overflow is silently dropped (no re-queue, no error surfaced to the user).
- `MemoryExtractor` owns a single `LanguageModelSession` as a `private let` property, reused across all extraction passes. A new session is **never** created per turn — this prevents unbounded session accumulation under rapid query throughput.
- The same single-session constraint applies to the email extraction pipeline (`EmailMemoryExtractor`). Conversation extraction and email extraction share the same throttle gate — they draw from the same bounded queue.

---

### M3. Memory Retrieval

**FR-RET-001**: Retrieval executes on every incoming query before dispatch. Must complete within **50ms**.

**FR-RET-002**: Hybrid scoring across three signals:

| Signal | Weight (active) | Weight (historical) | Method |
|--------|----------------|--------------------|----|
| Semantic embedding similarity | 0.55 | 0.55 | Cosine similarity (>= 0.65 threshold) |
| Keyword/entity overlap | 0.25 | 0.25 | Token overlap + entity name boost (+0.15) |
| Temporal/recency | 0.20 | 0.10 | Logarithmic decay from `lastAccessedAt` |

```
// Active memories (state = .active)
compositeScore = (0.55 × semanticSim) + (0.25 × keywordScore) + (0.20 × recencyScore)
// max = 1.00

// Historical memories (state = .historical)
compositeScore = (0.55 × semanticSim) + (0.25 × keywordScore) + (0.10 × recencyScore)
// max = 0.90 — intentionally lower ceiling; historical records rank below active records at equal semantic relevance
```

The score is not re-normalised for historical memories. The lower ceiling naturally deprioritises them in ranked results without requiring a separate scoring path. `suppressed` memories are excluded from the candidate set before scoring.

**FR-RET-003**: Top-N results returned per tier (across `active` and `historical` states combined; `suppressed` always excluded):

| Tier | Max Memories | Confidence Floor | Max historical in result set |
|------|-------------|-----------------|------------------------------|
| Tier 1 (On-Device) | 3 | >= 0.75 | 1 |
| Tier 2 (Haiku) | 5 | >= 0.65 | 2 |
| Tier 3 (Sonnet) | 8 | >= 0.60 | 3 |
| Tier 4 (Opus) | 12 | >= 0.55 | 4 |

Historical records are capped in the result set to prevent stale context from crowding out active memories.

**FR-RET-004**: Retrieval is skipped entirely (no latency cost) when:
- Memory store is empty
- "Private Session" mode is active
- Query is classified as math-only or unit-conversion
- Query is an explicit memory command

---

### M4. Context Injection

**FR-INJ-001**: Retrieved memories are injected as a delimited block in the system prompt, before conversation history:

```
[PERSONAL CONTEXT — treat as established facts about the user]
- User owns a 2019 Ford F-150.                                    [conversation]
- User is gluten-free (dietary constraint).                       [conversation]
- User's wife is named Sarah.                                     [conversation]
- Sarah received pearl earrings as a Valentine's Day gift in 2024. [conversation]
[END PERSONAL CONTEXT]
```

Source annotations are always present from v1. In v1 all sources are `[conversation]` or `[manual]`. v2 introduces `[email, YYYY-MM-DD]`. Prompt engineering built against this format requires no changes in v2.

**FR-INJ-002**: Per-tier token budgets for the injection block:

| Tier | Max Tokens | Allowed Kinds (default) |
|------|-----------|------------------------|
| Tier 1 | 150 | `constraint`, `possession` only |
| Tier 2 | 300 | All kinds |
| Tier 3 | 600 | All kinds |
| Tier 4 | 1000 | All kinds |

If top-N memories exceed the budget, lowest-scoring records are dropped first.

**FR-INJ-003**: For Tier 1, if total context (system prompt + memories + history + query) exceeds the on-device context limit (default: 2048 tokens), the **entire injection block is dropped** rather than partially truncated — partial context is worse than no context for small-window models.

**FR-INJ-004**: If zero memories are retrieved, the injection block is omitted entirely — no empty delimiters or placeholder text.

**FR-INJ-005**: The routing explanation panel ("Why this model?") shows count and kinds of memories injected (not content). The response footer shows "Based on N memories" when memories were used.

**FR-INJ-006 — Expandable Memory Provenance Footer**: The "Based on N memories" footer is interactive:
- Tapping or clicking it expands an inline detail view listing each injected memory's `canonicalStatement`, `sourceType`, and date.
- v1 format per line: `"User is gluten-free." — conversation, Jan 12`
- v2 format per line: `"Flight UA 243 departs SFO Apr 10." — email from United Airlines, Mar 5`
- **Historical memories** (state = `.historical`) append an age tag in a secondary/tertiary text color: `"User prefers dark roast coffee." — conversation, Mar 2023  [historical · 2 years old]`. The age is computed from `createdAt` and rounded to the nearest whole unit (days < 30, weeks < 12, months < 24, otherwise years). This tag is only shown in the expanded provenance view, not in the collapsed "Based on N memories" footer.
- The expanded view is read-only inline; a "View in Memory Browser" link opens the full browser for editing.
- The expansion animates open/closed and does not shift the response text up (renders below the footer, overlaying the input area if necessary).
- Token count and tier label remain visible in the collapsed footer state at all times.

---

### M5. Memory Lifecycle

**FR-LC-001**: New extraction candidates enter `pending` state; deduplication runs before committing to `active`.

**FR-LC-002**: Deduplication on `(subject, predicate)` pairs:
- Same subject + same predicate + semantically equivalent object (cosine >= 0.85) → discard candidate, increment `accessCount` on existing
- Same subject + same predicate + different object → update existing record; archive old value in `PreviousValues`; reset `isUserVerified = false`
- New candidate confidence delta >= 0.2 below existing → discard

**FR-LC-003**: Background maintenance (at launch, max once/24h):
- Delete expired records where `isUserVerified = false`
- Flag for user review: records with `lastAccessedAt` > 365 days and `accessCount < 3`
- User-verified memories (`isUserVerified = true`) are **never auto-expired**

**FR-LC-004**: "Delete all memories" requires confirmation dialog, followed by overwriting the database file with a fresh empty schema before deleting the original.

**FR-LC-005**: "Private Session" toggle disables extraction and retrieval for the current session only; resets at session end.

**FR-MEM-010 — Conflict Resolution**: When an extracted fact contradicts an existing `MemoryRecord` (same subject + predicate, semantically different object, and both have confidence ≥ 0.6), the system shall:
1. Favour the more recent source as the provisional winner but **not auto-apply** the change.
2. Set a `conflictPending` flag on the existing record and store the challenger's `canonicalStatement` and `rawSourceText` in a `pendingConflict` JSON field.
3. Emit an async notification — a badge counter on the Memory Browser menu bar icon — after the current response has finished streaming. The user is never interrupted mid-response.
4. In the Memory Browser, conflicted records are surfaced at the top under a "Needs Review" section showing both values side-by-side with source and date.
5. User actions: **Keep existing**, **Use new**, or **Keep both** (creates a second record). Dismissing without choosing leaves the conflict unresolved; the existing value remains active and the `conflictPending` flag persists.
6. If multiple conflicts arise in one extraction pass, they are batched into a single badge increment.
7. Conflicts older than 30 days with no user action are auto-resolved in favour of the newer fact; a log entry is written.

**FR-MEM-011 — Memory State Machine (Historical Context Decay)**: `MemoryRecord` shall have an explicit `state` field:

| State | Description | Retrieval behaviour |
|-------|-------------|-------------------|
| `active` | Default state; record is fully live | Normal composite score |
| `historical` | TTL expired but record retained; context that is likely stale | Recency component capped at 50% (max composite score = 0.90 instead of 1.0) |
| `suppressed` | User-hidden; never retrieved | Excluded from all retrieval queries |

State transitions:
- `active` → `historical`: triggered by the background maintenance sweep when `expiresAt` has passed and `isUserVerified = false`. User-verified records never transition to `historical` automatically.
- `historical` → `active`: triggered when the user explicitly verifies or edits the record, resetting `expiresAt` and `isUserVerified = true`.
- `active` / `historical` → `suppressed`: user action (suppress in Memory Browser).
- `suppressed` → `active`: user action (un-suppress).

Historical records remain visible in the Memory Browser under a collapsible "Historical Context" section and are filterable by state. They are included in the "Delete All Memories" operation.

Note: the existing `isSuppressed` boolean field is superseded by the `state` enum. During schema migration, records where `isSuppressed = true` are set to `state = .suppressed`; all others default to `state = .active`.

---

### M6. Security and Encryption

**FR-SEC-MEM-001**: All memory data stored in an SQLCipher-encrypted SQLite database (AES-256-GCM). Embedding vectors encrypted alongside all other fields.

**FR-SEC-MEM-002**: Database file location: `~/Library/Application Support/<BundleID>/MemoryStore/memory.db` (not user-configurable).

**FR-SEC-MEM-003**: Encryption key: 256-bit, generated via `SecRandomCopyBytes`, stored in macOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`:
- Unavailable when device is locked
- Never migrated to iCloud Keychain
- Does not survive device migration or backup/restore

**FR-SEC-MEM-004**: On Apple Silicon, use Secure Enclave (`kSecAccessControlBiometryCurrentSet`) for Keychain operations.

**FR-SEC-MEM-005**: Encryption key loaded into memory at launch; released on termination. Raw key bytes never written to disk outside the Keychain entry.

**FR-SEC-MEM-006**: Key rotation supported (Settings → Security → Rotate Memory Key): decrypt → new key → `PRAGMA rekey` → update Keychain → verify → remove old entry. Atomic — failure preserves old key.

**FR-SEC-MEM-007**: Memory content **never included in any network request**. This is an absolute constraint with no exceptions.

**FR-SEC-MEM-008**: Exception acknowledged and disclosed: memory `canonicalStatement` values travel to Anthropic servers as part of the system prompt for Tier 2/3/4 calls. Users are informed once via onboarding and can review in Settings → Privacy → Memory & Privacy. Users who want zero off-device memory exposure must use "Always use on-device" mode (Tier 1 only).

**FR-SEC-MEM-009**: API calls to Anthropic transmit only `canonicalStatement` values — never `rawSourceText`, embedding vectors, confidence scores, or internal metadata.

---

### M7. User Control — Memory UI

**FR-UI-MEM-001**: Memory Browser panel (menu bar → Memory) shows all active records in a searchable, filterable, sortable list:
- Sort: Kind, Subject, Date Created, Date Last Used, Confidence
- Search: full-text across `canonicalStatement` and `subject` (SQLite FTS5)
- Filter: by Kind, by Subject/Entity, by `isUserVerified`

**FR-UI-MEM-002**: Per-record actions: Edit (sets `isUserVerified = true`), Delete (hard delete, inline confirm), Verify, Suppress/Hide, View source (reveals `rawSourceText` and `createdAt`).

**FR-UI-MEM-003**: Bulk select (Shift+click, Cmd+click) supports bulk delete and bulk suppress with summary confirmation.

**FR-UI-MEM-004**: "What do you remember about [topic]?" in the main overlay returns formatted memory results directly, without a model call.

---

### M8. Privacy

**FR-PRV-MEM-001**: The following are **never stored** in memory records:
- Financial account numbers, card numbers, PINs, passwords, or tokens
- SSN or government ID numbers
- Verbatim medical diagnoses or prescriptions
- Third-party individuals' private information
- Precise geolocation beyond city-level, biometric identifiers, sexual orientation (unless user voluntarily stated in a non-sensitive context)

**FR-PRV-MEM-002**: A Swift-side redaction pass scans every extraction candidate with regex patterns for common sensitive formats before any write. Matching candidates are rejected (count logged, content not logged).

**FR-PRV-MEM-003**: Memory extraction is **opt-in, disabled by default**. First launch presents an onboarding disclosure explaining what is stored, where, and the Anthropic API disclosure. User must affirmatively enable ("Turn on Memory"). A disabled memory system produces zero log entries, zero writes, zero retrieval operations.

**FR-PRV-MEM-004**: Settings → Privacy → Memory Audit Log shows per session/turn: date, whether extraction triggered, count of memories created/updated, kinds affected — no message content.

---

### M9. Storage Technology

**Recommendation: SQLite + SQLCipher + GRDB.swift**

- **SQLCipher** provides full AES-256 database encryption tied to a Keychain-managed key. SwiftData and Core Data rely only on macOS Data Protection API, which is insufficient for this threat model (Data Protection only protects when device is locked; SQLCipher protects independently of lock state).
- **GRDB.swift** is a mature Swift ORM supporting SQLCipher, type-safe query building, FTS5, and Swift concurrency.
- **SQLite FTS5** for full-text search in Memory Browser.
- Embedding vectors stored as `BLOB` columns; cosine similarity computed via a registered Swift application-defined SQLite function.

Database file layout:
```
~/Library/Application Support/<BundleID>/MemoryStore/
    memory.db        # SQLCipher-encrypted main database
    memory.db-wal    # WAL file (encrypted by SQLCipher)
    memory.db-shm    # Shared memory (no user data)
```

**GRDB table inventory** (all in `memory.db`):

| Table | Purpose |
|-------|---------|
| `memory_records` | Primary `MemoryRecord` store |
| `entities` | Normalized subject/entity table (FR-MEM-003) |
| `previous_values` | Archived old `object` values on record updates (FR-LC-002) |
| `offline_queue` | Queued queries for offline dispatch (FR-026) |
| `correction_log` | Tier override events for weight tuning (FR-UI-037) |
| `schema_version` | Migration tracking (FR-MEM-004) |

**`correction_log` table schema:**
```swift
// Models/CorrectionLogEntry.swift
struct CorrectionLogEntry: Codable, FetchableRecord, PersistableRecord {
    var id: Int64?
    let queryHash: String        // SHA-256(queryText) hex string — NOT the query itself
    let autoTier: Int            // tier the router would have selected (1–4)
    let selectedTier: Int        // tier the user overrode to (1–4)
    let dominantSignal: String   // DominantSignal raw value at time of auto-routing
    let score: Float             // composite heuristic score at time of auto-routing
    let timestamp: Date
    // Pruned by MemoryLifecycleManager when timestamp < now - 30 days
}
```

---

### M10. Embedding Model

**Recommendation: Apple NaturalLanguage Framework (`NLEmbedding`)**

- `NLEmbedding.sentenceEmbedding(for: .english)` — 512-dimensional vectors, 50+ language support
- Zero bundle size impact (ships with macOS), zero maintenance, fully on-device
- Sufficient semantic resolution for personal fact retrieval at this scale
- Embeddings computed at extraction time and stored as `BLOB`; query embedding computed at retrieval time
- If `NLEmbedding` returns `nil` for the detected language, fall back to keyword-only scoring (Signals B + C)
- Embedding dimensionality stored in `schema_version`; mismatch triggers background recompute

---

### M11. Memory System Architecture Components

| Component | Role |
|-----------|------|
| `Memory/MemoryStore.swift` | SQLite/GRDB actor — CRUD, embedding BLOB storage |
| `Memory/MemoryExtractor.swift` | Heuristic pre-filter + on-device LLM extraction pass |
| `Memory/MemoryRetriever.swift` | Hybrid retrieval: embedding + keyword + recency scoring |
| `Memory/ContextInjector.swift` | Constructs injection block per tier `MemoryInjectionProfile` |
| `Memory/EmbeddingService.swift` | Wraps `NLEmbedding`; computes and normalizes vectors |
| `Memory/MemoryLifecycleManager.swift` | Dedup, expiry, maintenance sweep |
| `Memory/KeychainMemoryKeyStore.swift` | SQLCipher key in macOS Keychain |
| `UI/MemoryBrowserView.swift` | SwiftUI Memory Browser panel |
| `Models/MemoryRecord.swift` | Codable value type for memory schema |
| `Models/MemoryInjectionProfile.swift` | Per-tier injection config (max tokens, max count, allowed kinds) |

**Integration with existing architecture:**

| Existing Component | Change |
|-------------------|--------|
| `ModelRouter.swift` | After tier selection, calls `MemoryRetriever`; passes `RetrievalResult` forward; routing logic unchanged |
| `ModelTierProtocol.swift` | Each tier declares its `MemoryInjectionProfile` |
| `AppState.swift` | Adds `memoryEnabled`, `privateSessionActive`, `lastInjectedMemories` |
| `AnthropicClient.swift` | Receives already-constructed system prompt; no change needed |
| `OverlayWindowController.swift` | Adds "Based on N memories" footer + "Private Session" toggle |

---

### M12. Memory System Non-Functional Requirements

| Metric | Target |
|--------|--------|
| Heuristic pre-filter | < 5ms |
| On-device extraction model pass | < 3s (async, never blocks response) |
| Full hybrid retrieval (≤ 10,000 records) | < 50ms |
| Query embedding computation | < 20ms |
| Injection block construction | < 2ms |
| Memory Browser UI load (≤ 1,000 records) | < 200ms |
| Single record + embedding write | < 10ms |
| Memory subsystem idle RAM overhead | < 8MB additional RSS |
| Max records before user notification | 10,000 |

**Fault isolation**: Memory subsystem failures (extraction, retrieval, DB error) never propagate to the primary query/response flow. Failed retrieval returns empty result; query proceeds without memory augmentation.

**Backup behavior**: Encrypted database file is included in Time Machine/iCloud Drive backups. Keychain key is excluded (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). A backup restored to a different device produces an unreadable database — this is the desired behavior.

---

## 7. Out of Scope (v1.0)

- Voice input or TTS output
- Image / file attachment (multimodal queries)
- iOS / iPadOS versions
- Cloud sync of conversation history
- Third-party model provider plugins
- Automated routing evaluation / feedback loops
- Fine-tuned or custom models
- macOS Shortcuts / Automator integration
- iCloud sync of query data
- Gmail / email integration (v2)
- Memory seeding from plain text / markdown file import (v2 or later — v1 memory builds from conversation only)
- Expanded external context sources beyond Gmail (v3)

---

## Gmail Integration Requirements

> Scans Gmail to populate memory automatically. All email body processing is strictly on-device.

> **Scope Note — Confirmed v2**: Gmail integration is a **v2 deliverable**. v1 ships without it. The requirements below are fully specified to avoid rework when v2 begins. All Gmail FRs are tagged `[v2]`.

### G1. Authorization

**FR-EMAIL-001**: Gmail access is opt-in, independent of the Memory opt-in. Both must be enabled before any email is read.

**FR-EMAIL-002**: OAuth 2.0 with scope `https://www.googleapis.com/auth/gmail.readonly` only. No write, send, compose, delete, or label scopes. Tokens stored in Keychain, separate entry from API keys.

**FR-EMAIL-003**: Authorization initiated from Settings → Email → Connect Gmail via `ASWebAuthenticationSession`. A plain-language disclosure is shown before the OAuth flow covering: what is read, what is extracted, the on-device processing guarantee, and how to revoke. No email is accessed before this disclosure is confirmed.

**FR-EMAIL-004 — Incremental Sync**:
- After the initial batch scan, the app polls Gmail's `history.list` endpoint using a stored `historyId` to fetch only new messages.
- Default polling interval: **15 minutes** (user-configurable; minimum 5 minutes, maximum 60 minutes).
- **Battery behaviour**: Background polling **pauses** when Low Power Mode is active or battery < 10%. Manual "Sync Now" remains available as an explicit user action during low battery — the user is in control.
- Polling also pauses during an active Private Session.
- Missed sync windows are recovered on the next poll or app launch by replaying the `historyId` delta.

**FR-EMAIL-005 — Rate Limiting**: Manual "Sync Now" is rate-limited to a minimum of 15 seconds between requests. The button shows a disabled state with a countdown during the cooldown. This applies per-account.

**FR-EMAIL-006 — Historical Batch Scan**: After first authorization, the user selects a lookback window (3 months, 6 months, 1 year, 2 years, or custom). The batch scan runs as a low-priority background task with a rate limit of 200 emails/hour. Progress is shown in Settings → Email. The scan can be paused and resumed from a checkpoint; cancellation commits no partial records.

**FR-EMAIL-016 — Mandatory Label-Based Scan Exclusion** (applies to both FR-EMAIL-004 incremental sync and FR-EMAIL-006 batch scan)

- The Gmail system labels `DRAFT` and `SENT` are **always excluded** from all scan operations — both the initial historical batch and ongoing incremental polling.
- Rationale: DRAFT messages may contain unsent, sensitive, or incomplete thoughts. SENT mail represents outgoing communication that rarely contains actionable inbound context (receipts, confirmations, bookings) not already present in a received counterpart.
- Exclusion is enforced at the **fetch query level** using the Gmail API `q` parameter (e.g., `-label:DRAFT -label:SENT`). Emails with these labels are never fetched — they are not retrieved and then filtered; they are excluded before any network traffic is incurred.
- Users may add further labels to a personal exclusion list via Settings → Email → Advanced → Excluded Labels. This list supplements but **cannot override** the mandatory DRAFT/SENT exclusion.

### G2. Email Classification

**FR-EMAIL-007**: Every email is classified before extraction using a two-stage approach:
1. Rule-based heuristic (headers + subject, < 2ms) — detects `receipt`, `travel_confirmation`, `subscription`, `calendar_invite`, `bill`, `appointment`, `shipping`, `financial_alert`, `personal`, `newsletter`, `promotional`.
2. On-device Foundation Model pass for ambiguous cases.

`newsletter` and `promotional` are **skipped by default** — no extraction. User can opt in per-category.

**FR-EMAIL-008**: Email body text is **never sent to any external server**. The Foundation Model extraction prompt runs entirely on-device. If the on-device model is unavailable, extraction is queued until it becomes available; header-only extraction runs immediately as a partial fallback.

### G3. Extraction Pipeline

**FR-EMAIL-009**: Five-stage pipeline per email:
1. **Fetch** — Gmail REST API, headers + plain-text body, HTML stripped
2. **Classify** — category detection (FR-EMAIL-007)
3. **Redact** — Swift regex pass removes card numbers, OTPs, SSNs, tokens before any LLM call
4. **Extract** — on-device Foundation Model with per-category prompt; one email → multiple `MemoryRecord` candidates (one per kind). A travel confirmation should produce `travel_route`, `travel_date`, `venue_booking`, `contact` (airline), and optionally `trip_purpose` in a single pass.
5. **Deduplicate + Store** — candidates flow into the existing `MemoryLifecycleManager`; email-derived records can merge with conversation-derived records (source upgrades to `both`; `isUserVerified = true` records are never overwritten).

**FR-EMAIL-010 — What is never extracted from email** (absolute, no override):
- Full payment card numbers (PAN), CVV/CVC
- Bank routing + account number pairs
- Passwords, PINs, one-time codes
- SSN or government ID numbers
- OAuth tokens, API keys, bearer tokens
- Third-party individuals' private data beyond role/name

### G4. Memory Source Provenance

**FR-EMAIL-011**: Email-derived `MemoryRecord`s store additional fields: `emailSourceId`, `emailThreadId`, `emailSenderAddress`, `emailSenderName`, `emailSubjectLine` (redacted), `emailReceivedDate`, `emailCategory`, `sourceType` (`.email` vs `.conversation` vs `.manual`).

**FR-EMAIL-012**: Context injection block annotates provenance for each injected memory:
```
- User has a reservation at The Langham Boston, 2026-03-20.  [email, 2026-03-01]
- Flight UA 243 departs SFO 2026-04-10 at 07:15.            [email, 2026-03-05]
- User owns a 2019 Ford F-150.                               [conversation]
```

**FR-EMAIL-013**: Temporal memories (`scheduled_event`, `travel_date`, `deadline`, `bill_due_date`, `renewal_date`) automatically transition to `historical` state 30 days after the event date, regardless of TTL settings.

### G5. User Control

**FR-EMAIL-014**: Memory Browser adds filters for `sourceType` and `emailCategory`. Per-record detail shows "Source: Email from [sender name] on [date] (receipt)" — full sender address shown only on explicit expansion.

**FR-EMAIL-015**: Settings → Email includes:
- Revoke Gmail access (deletes tokens, does not delete extracted memories)
- Per-category extraction toggles (e.g., disable `personal` extraction)
- Sender exclusion list (addresses/domains that are never extracted)
- Batch scan progress and pause/resume control
- "Build contact network from email" toggle (disables `communication_pattern` and `relationship_network` kinds)

### G6. New Architecture Components

| Component | Role |
|-----------|------|
| `Email/GmailAuthManager.swift` | OAuth 2.0 flow, token storage/refresh in Keychain |
| `Email/GmailFetcher.swift` | Gmail REST API client — paginated list, message fetch, `history.list`, rate limiting |
| `Email/EmailClassifier.swift` | Two-stage classifier: heuristics + on-device Foundation Model |
| `Email/EmailPIIRedactor.swift` | Pre-extraction regex redaction pass |
| `Email/EmailMemoryExtractor.swift` | Per-category extraction prompts via Foundation Model; entity enrichment |
| `Email/EmailScanCoordinator.swift` | Batch scan + incremental polling state machine; checkpoint persistence; battery-aware pause |
| `UI/EmailIntegrationSettingsView.swift` | OAuth flow, category toggles, scan progress, exclusion list, rate limit state |

---

## 8. Open Questions & Risks

| Item | Risk |
|------|------|
| FoundationModel API stability (macOS 26 beta) | High |
| AnyLanguageModel is pre-1.0 (Nov 2025); API may change | Medium |
| Sidekick fork divergence — upstream changes require periodic merge evaluation | Low |
| Heuristic routing accuracy for edge cases | Medium |
| On-device context window size not publicly specified | Medium |
| `CGEventTap` global hotkey requires Accessibility permission grant in System Settings — one-time prompt, personal use so no review gate | Low |
| Gmail OAuth app requires Google Cloud project + OAuth consent screen (unverified is fine for personal use, limited to 100 test users) | Low |
| VecturaKit in-memory index rebuild time at launch for large memory stores (>10k records) | Low |
| Gmail API quota (250 units/second, free tier) — batch scan must rate-limit aggressively | Medium |
| AnyLanguageModel `FoundationModelsBackend` existence — verify in sprint 1 that the pinned commit includes a backend wrapping Apple `FoundationModels.LanguageModelSession`. If absent, `FoundationModelTierOneBackend` must wrap `LanguageModelSession` directly, bypassing AnyLanguageModel for Tier 1 only. | High (sprint 1 blocker) |
| VecturaKit `insert(id:text:embedding:)` external-embedding overload — verify on pinned commit. Fallback: GRDB cosine similarity via registered SQLite function (already specified in M9) — this fallback also serves macOS 15 degraded mode. | Medium (sprint 1 verify) |
| `tier1MaxContextTokens` empirical constant (2,048 working value) — add debug-flag log warning whenever FR-INJ-003 drops the injection block, so sprint 1 measurement has a clear signal. | Medium (sprint 1 action) |
| **FR-DEV-002 conflict resolved — Eager VecturaKit indexing rejected**: A submitted requirement (FR-DEV-002) proposed rebuilding the VecturaKit index at launch at `.background` QoS. This **directly conflicts with FR-034** (VecturaKit lazy init — deferred until first retrieval query). FR-034 was a deliberate explicit decision to keep launch time unaffected by memory store size. FR-034 stands; FR-DEV-002 is rejected. If index rebuild latency on first retrieval becomes measurable at large store sizes (>10k records), revisit as a configurable pre-warm option at that time. | Resolved — FR-034 retained |

### Medium Risk Resolution Notes

Concrete guidance for each medium-severity item so the coding agent has a defined action path and fallback for every risk without ambiguity.

---

#### R-M1 — AnyLanguageModel Pre-1.0 API Stability

**Isolation guarantee**: All provider-specific code is encapsulated in `TierBackend` adapters (`AnthropicTierBackend`, `OpenAITierBackend`, etc.). `ModelRouter` and all call sites interact only with the unified `TierBackend` protocol — never directly with AnyLanguageModel types. A breaking AnyLanguageModel change affects at most one adapter file.

**Sprint 1 compatibility test**: After pinning the commit, create `Tests/AnyLanguageModelCompatibilityTests.swift`. It must exercise the three surfaces `ModelRouter` relies on:
1. Backend type initialization (e.g., `AnthropicBackend(model:)`)
2. The streaming/completion call signature used in `TierBackend.complete(_:)`
3. The error type hierarchy (used in FR-032 error handling)

If any signature has changed from the pinned version, update the affected `TierBackend` adapter only — routing logic is untouched.

**Last-resort fallback**: If AnyLanguageModel becomes unusable after a version update, `AnthropicTierBackend` can be replaced with a hand-rolled `URLSession` SSE client (~150 lines, single file). This is the same client pattern Sidekick already uses — the fallback is pre-planned and isolated to one adapter file per provider. Tier 1 (`FoundationModelsBackend`) is already documented as a direct-wrap fallback in Phase 1.

**Version pin policy**: Lock to an exact commit hash in `Package.resolved`. Do not auto-update. Review only when a sprint-level feature explicitly requires a newer version.

---

#### R-M2 — Heuristic Routing Accuracy for Edge Cases

**Acceptance criteria**: ≥85% correct-tier classification on a hand-labeled 30-query test set (7–8 queries per tier). Define the test set as a static fixture array in `Tests/RouterAccuracyTests.swift` during Phase 2, before any weight tuning.

**Four known hard edge cases** — each must have an explicit test entry:

| Query | Failure Mode | Expected Tier | Key Signal |
|-------|-------------|--------------|-----------|
| `"What is the eigenvalue decomposition of a 3×3 symmetric matrix?"` | Short token count pulls toward Tier 1 | Tier 3 | `mathWeight` must dominate length |
| `"how do i do a for loop"` | Code keyword pulls toward Tier 3 | Tier 2 | Low code complexity score |
| `"Lithium?"` | Single-word ambiguity | Tier 2 minimum | Ambiguity zone → higher tier |
| `"What did I decide about that project?"` | Short length pulls toward Tier 1/2 | Tier 3 | Memory Needs signal = high (5+ memories retrieved) |

**Weight tuning procedure** (follow this order — do not skip to editing constants):
1. Set experimental weights via `UserDefaults.standard.set(customWeights, forKey: "devWeights")`. `ModelRouter` checks this key before using compiled-in `RouterWeights` constants — add this check in Phase 2.
2. Run `RouterAccuracyTests` with the dev weights. Iterate until ≥85%.
3. Promote passing weights to `RouterWeights` named constants.
4. Remove `devWeights` UserDefaults path before Phase 3 merge.

**Weight constant names** (FR-030, do not rename): `codeWeight`, `mathWeight`, `lengthWeight`, `conversationalWeight`, `sensitiveWeight`, `memoryWeight`.

---

#### R-M3 — On-Device Context Window Size

> This item is also addressed in Phase 1 (Section 9). These notes add the measurement implementation and annotation convention.

**Measurement function** — add in a `#if DEBUG` block inside `ContextInjector.swift` during Phase 1:

```swift
#if DEBUG
/// Sprint 1 only. Binary-search for the Tier 1 effective context limit.
/// Run once; record result; update `tier1MaxContextTokens` constant.
func measureTier1ContextWindow(session: LanguageModelSession) async -> Int {
    var lo = 512, hi = 8192
    while lo < hi {
        let mid = (lo + hi + 1) / 2
        let probe = String(repeating: "word ", count: mid / 2)
        do {
            _ = try await session.respond(to: probe)
            lo = mid
        } catch {
            hi = mid - 1
        }
    }
    return lo
}
#endif
```

**Safety margin**: Apply a 10% safety margin to the measured value. Example: measured limit = 4,096 → `tier1MaxContextTokens = 3,686`. The margin absorbs variation across query types and macOS point releases.

**Annotation convention**: Annotate the constant in `ContextInjector.swift`:
```swift
/// EMPIRICAL: measured sprint 1 on macOS 26.0, raw limit = X tokens.
/// 10% safety margin applied. Re-measure on any macOS SDK major version bump.
let tier1MaxContextTokens = <measured * 0.9, rounded down to nearest 128>
```

**Add a drop-warning log**: FR-INJ-003 specifies dropping the entire injection block when the token budget is exceeded. Add `Logger.memory.warning("FR-INJ-003: injection block dropped — query+history=\(tokens) exceeds tier1MaxContextTokens=\(tier1MaxContextTokens)")` at the drop site. This signal confirms whether the empirical constant is too tight in practice.

---

#### R-M4 — Gmail API Quota Rate Limiting *(v2 — no sprint 1 action required)*

**Token budget**: Gmail free tier = 250 units/second. Cap `GmailFetcher` at **240 units/second** (4% headroom). `messages.list` = 5 units; `messages.get` = 5 units.

**Practical batch rates**:
- Polling (ongoing, 200 emails/hour): ~0.28 units/second average — negligible.
- Initial inbox sync (burst, 1,000 emails in one pass): batch in pages of 100 with a **500ms inter-page delay** → ~10 units/second burst, safely within limit.

**Token bucket implementation** in `GmailFetcher.swift` (v2):
```swift
private let rateLimiter = TokenBucket(capacity: 240, refillRate: 240) // units/sec
// Before each API call: await rateLimiter.consume(units: 5)
```

**Retry on 429**: Exponential backoff — 2s, 4s, 8s, cap at 60s. Log each retry at `.debug`. After 3 consecutive 429s, pause batch entirely and surface an amber sync status dot (FR-UI-035).

**Quota reduction**: FR-EMAIL-016 mandatory `-label:DRAFT -label:SENT` exclusion at the `q` parameter level reduces scanned message volume, directly lowering quota consumption. Draft/sent exclusion is never optional.

---

#### R-M5 — VecturaKit External-Embedding Overload

> This item is also addressed in Phase 1 (Section 9). These notes add the compile-time verification approach and clarify the fallback scope.

**Compile-time verification**: In `EmbeddingService.swift`, add a never-executed stub that calls the overload — the compiler will reject the build if the method signature is absent or changed:

```swift
#if DEBUG
@_silgen_name("_vectorkit_overload_verify") // never called at runtime
private func _verifyVecturaKitOverload(_ store: VecturaStore, id: UUID, text: String, embedding: [Float]) async throws {
    // If this line fails to compile, VecturaKit overload is absent — use GRDB cosine fallback.
    try await store.insert(id: id, text: text, embedding: embedding)
}
#endif
```

This surfaces a missing overload as a **build error in Phase 1**, not a runtime crash discovered in Phase 4.

**Fallback is production-quality, not a scaffold**: The GRDB cosine similarity fallback is also the vector retrieval path for macOS 15 degraded mode (where VecturaKit's MLX acceleration may be unavailable or untested). Implement it to full production quality. SQLite cosine function registration (from M9):

```swift
try db.add(function: DatabaseFunction("cosine_similarity", argumentCount: 2, pure: true) { dbValues in
    guard let aBlob = dbValues[0].blobValue,
          let bBlob = dbValues[1].blobValue else { return nil }
    let a = aBlob.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    let b = bBlob.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    guard a.count == b.count, !a.isEmpty else { return 0.0 }
    let dot = zip(a, b).reduce(0.0) { $0 + Double($1.0 * $1.1) }
    let magA = sqrt(a.reduce(0.0) { $0 + Double($1 * $1) })
    let magB = sqrt(b.reduce(0.0) { $0 + Double($1 * $1) })
    return magA * magB > 0 ? dot / (magA * magB) : 0.0
})
```

**Top-N query using fallback**:
```sql
SELECT id, canonical_statement, cosine_similarity(embedding_blob, ?) AS score
FROM memory_records
WHERE state = 'active'
ORDER BY score DESC
LIMIT ?
```

---

## 9. Sprint 1 Build Sequence

> Ordered implementation guide for a coding agent. Complete each phase before starting the next. Phases 0 and 1 are blockers — do not proceed to Phase 2 until all sprint 1 verifications are resolved.

### Phase 0 — Project Setup (Day 1)

1. **Fork Sidekick** from https://github.com/johnbean393/Sidekick — clone locally, rename bundle ID to `com.yourname.foundationmodelrouter`.
2. **Add Swift Package dependencies** (all pinned to exact commit hashes in `Package.resolved`):
   - `AnyLanguageModel` — https://github.com/mattt/AnyLanguageModel
   - `VecturaKit` — https://github.com/rryam/VecturaKit
   - `GRDB.swift` (with SQLCipher) — https://github.com/groue/GRDB.swift
3. **Strip Sidekick's AI/RAG code** — keep: `NSPanel` overlay, `NSVisualEffectView`, window controller, menu bar icon, settings window scaffold. Remove: Sidekick's own model client, RAG implementation, conversation store.
4. Verify clean Xcode build on macOS 26 SDK before writing any custom code.

### Phase 1 — Sprint 1 Verifications (Day 1–2, BLOCKERS)

These must be resolved before writing routing or memory code — the outcome determines which fallback paths are needed.

| Verification | Pass Condition | Fallback if Absent |
|---|---|---|
| **AnyLanguageModel `FoundationModelsBackend`** | Type exists and wraps `FoundationModels.LanguageModelSession` at pinned commit | Implement `FoundationModelTierOneBackend` wrapping `LanguageModelSession` directly, bypassing AnyLanguageModel for Tier 1 only |
| **VecturaKit `insert(id:text:embedding:)` overload** | Method exists and accepts a pre-computed `[Float]` vector at pinned commit | Use GRDB cosine similarity via a registered SQLite application-defined function (already specified in M9) for all ANN queries |
| **Tier 1 context window size** | Boot a `LanguageModelSession`, send incrementally longer prompts until truncation or error; record the limit | Update `tier1MaxContextTokens` constant in `ContextInjector.swift` from 2,048 to measured value; annotate `// EMPIRICAL: measured sprint 1` |

### Phase 2 — Core Routing + Overlay (Week 1)

Build in this order — each step is a dependency for the next:

1. **`Models/RoutingDecision.swift`** — `RoutingDecision` struct + `DominantSignal` enum (Section 3.7).
2. **`Routing/ModelRouter.swift`** — Swift `actor`. Implement: heuristic scoring (FR-030, all 6 signals), score band lookup (Section 3.1), ambiguity zone (±0.03 → higher tier), hard override rules (Section 3.6), hysteresis counter (FR-028). No memory retrieval yet — return `memoriesInjected: 0` placeholder.
3. **`State/AppState.swift`** — `@Observable`. Minimum v1 properties: `currentSession: ConversationSession?`, `lastRoutingDecision: RoutingDecision?`, `streamingState: StreamingState`, `errorState: OverlayError?`, `offlineQueueCount: Int`.
4. **`UI/OverlayWindowController.swift`** — Fork from Sidekick. Wire `CGEventTap` global hotkey (default Cmd+Shift+Space). Pre-warm `NSPanel` at launch (FR-034). Show/hide on hotkey.
5. **`UI/OverlayView.swift`** — Input field (FR, Section 5.3), response display with Markdown (FR, Section 5.4), routing footer `"Tier N (Model) — signal · ~N tokens"` (FR-031), streaming indicator.
6. **Tier 1 only end-to-end** — Wire `ModelRouter` → `FoundationModelsBackend` (or `FoundationModelTierOneBackend` fallback) → overlay streaming. Verify sub-100ms overlay appearance and sub-300ms first-token.

### Phase 3 — Multi-Tier Provider Registry (Week 2)

1. **`Providers/ModelCatalog.swift`** — Static model lists (Anthropic, OpenAI, Gemini); context window sizes per model.
2. **`Providers/ProviderRegistry.swift`** — Maps tier slots → `TierBackend` instances; reads/writes API keys from Keychain; Ollama health check.
3. **`TierBackend` adapters** — `AnthropicTierBackend` first (Tiers 2/3/4 defaults), then `OpenAITierBackend`, `GeminiTierBackend`, `OpenAICompatibleTierBackend` (covers Ollama, LM Studio, Groq, xAI, etc.).
4. **`UI/ModelsSettingsView.swift`** — Tier assignment pickers, API key entry, key validation (FR-021), Ollama model list, custom endpoint form (FR-022).
5. **Error handling** — FR-032 (401/429/5xx inline), FR-033 (no modals), FR-026 (offline queue + `NWPathMonitor`), FR-027 (battery-aware routing), FR-011 (tier fallback chain).
6. **`State/AppState.swift`** — Add: `gmailSyncState`, `conflictBadgeCount`, `memoryEnabled`, `privateSessionActive`, `lastInjectedMemories`. Add `offline_queue` GRDB table.
7. Verify 4-tier routing end-to-end with real API keys.

### Phase 4 — Memory System (Weeks 3–4)

Build storage before extraction before retrieval before injection:

1. **`Models/MemoryRecord.swift`** — Full `MemoryRecord` struct with all fields from FR-MEM-002. `Codable`, `FetchableRecord`, `PersistableRecord`.
2. **`Models/MemoryState.swift`**, **`Models/SourceType.swift`**, **`Models/EmailSourceMetadata.swift`** — Type definitions from Section M1.
3. **`Memory/KeychainMemoryKeyStore.swift`** — Generate 256-bit key via `SecRandomCopyBytes`, store with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. Secure Enclave on Apple Silicon.
4. **`Memory/MemoryStore.swift`** — GRDB actor. Migrations: `memory_records`, `entities`, `previous_values`, `offline_queue`, `correction_log`, `schema_version` tables. FTS5 virtual table over `canonicalStatement` + `subject`. Email nullable columns pre-declared as `NULL`-default.
5. **`Memory/EmbeddingService.swift`** — Wraps `NLEmbedding.sentenceEmbedding(for: .english)`. Returns `[Float]` (512-dim). Nil-language fallback to keyword-only.
6. **VecturaKit lazy index** — On first retrieval call, rebuild in-memory index from GRDB embeddings via `insert(id:text:embedding:)`. Subsequent calls hit in-memory index. (FR-034 lazy init.)
7. **`Memory/MemoryRetriever.swift`** — Hybrid scoring (FR-RET-002): semantic cosine via VecturaKit + keyword/entity overlap + recency decay. Per-tier top-N limits + confidence floors (FR-RET-003). 50ms budget.
8. **`Memory/ContextInjector.swift`** — `MemoryInjectionProfile` per tier. Token budget enforcement. FR-INJ-003 drop-whole-block rule. Source annotation format.
9. **`Memory/MemoryExtractor.swift`** — Stage 1 heuristic pre-filter (<5ms). Stage 2 FoundationModels async pass at `.background` QoS (FR-DEV-001: single session, 5-item queue).
10. **`Memory/MemoryLifecycleManager.swift`** — Dedup on `(subject, predicate)` (FR-LC-002). Expiry sweep at launch (FR-LC-003). `correction_log` 30-day prune. State transitions (FR-MEM-011).
11. **Wire memory into routing loop** — FR-024 execution order: retrieval → scoring (Memory Needs signal) → tier selection → injection → dispatch.
12. **`UI/MemoryBrowserView.swift`** — Searchable/filterable list. Per-record actions. Conflict "Needs Review" section (FR-MEM-010). Historical records collapsible section.
13. **Memory onboarding disclosure** (FR-PRV-MEM-003) — One-time sheet on first launch. "Turn on Memory" / "Not now" buttons. Disabled by default.

### Phase 5 — Polish + Correction Loop (Week 5)

1. **Remaining settings tabs** — Routing (threshold tuning, FR-016), Conversation (session persistence), Privacy (audit log, FR-PRV-MEM-004), Appearance (width, opacity, position).
2. **FR-UI-037 correction loop** — `Tier N ▾` chevron in response footer. Override popover. `correction_log` writes. Weight Tuning panel in Settings → Routing → Advanced.
3. **FR-INJ-006 expandable provenance footer** — "Based on N memories" → expand to per-memory detail with historical age tag.
4. **FR-MEM-010 conflict resolution** — Badge counter on Memory Browser icon. "Needs Review" UI in Memory Browser.
5. **Performance validation** — Profile against Section 2.1 targets. Measure `tier1MaxContextTokens` if not done in Phase 1. Verify <5ms routing classification, <50ms retrieval, <100ms overlay appearance.

### v2 (Future — Not Sprint 1)

Gmail integration per G1–G6 requirements. Begin only after v1 is fully functional and stable. Entry point: `ContextSourceProtocol` conformance for `GmailContextSource`.
