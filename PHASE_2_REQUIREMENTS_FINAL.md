# Phase 2 Requirements — Foundation Model Router
## Version 2.2 (Finalized for Implementation)

**Status:** ✅ READY FOR KICKOFF
**Entry Point:** Phase 1 Complete (Routing Engine + Provider Integration)
**Target Completion:** 4–6 weeks with parallel sub-agent work
**Last Updated:** 2026-03-15

---

## Finalized Decisions Summary

All 10 product decisions have been confirmed:

| # | Question | Decision | Impact |
|----|----------|----------|--------|
| 1 | macOS version (26 vs. 15) | **26 is correct** | Tier 1 unavailable until macOS 26 ships; Phase 2 works on macOS 15+ with graceful degradation |
| 2 | Session timeout (last query vs. window hidden) | **Window hidden (Option B)** | Visible overlay never times out; hidden overlay times out after 30min inactivity |
| 3 | Smart Archive scope | **Include in Phase 2** | Add Disposable/High-Value email classifier; requires soft-delete + 7-day retention |
| 4 | Memory retrieval latency | **Relax to 100ms p95** | Realistic with SQLCipher; 50ms target deferrable |
| 5 | Email sync defaults | **Every 15 min, 180-day lookback** | Aggressive sync (quarter-year history); scheduled background task |
| 6 | Email deduplication | **MessageId only** | Simple, reliable; content-hash approach deferred to Phase 3 |
| 7 | Cross-session history | **Allow resume** | Show "Resume session from [date]?" on overlay reopen; save session summaries |
| 8 | Logging | **Enabled by default** | Store routing decisions (queries excluded) in debug_logs table; settable in Advanced |
| 9 | Settings UI depth | **Advanced** | All options exposed: tier weights, extraction thresholds, memory re-scoring, logging level |
| 10 | Battery warning | **Warning only** | Show advisory; no forced downgrade; user choice |

---

## Architecture Decisions (Addressing Blockers)

### Blocker #1: macOS Version Strategy (Resolved)

**Decision:** macOS 26 is intentional (future OS version).

**Implementation:**
- Phase 1 FoundationModels: Requires macOS 26+
- Phase 2 NLEmbedding: Requires macOS 15+
- Phase 2 can ship now; Tier 1 will be unavailable until macOS 26
- **Graceful Degradation:** If Tier 1 unavailable (FoundationModels not found):
  - Memory extraction: Use heuristic + Tier 2 (Haiku) as fallback
  - Memory search: Use BM25-only (no vector search if NLEmbedding unavailable)
  - Routing: Works normally; Tier 1 simply marked as unavailable
  - App continues to function; just slower/lower-quality until macOS 26

**Package.swift Update:**
- Keep minimum `.macOS(.v14)` for backward compatibility
- FoundationModels availability: runtime check `#available(macOS 26, *)`
- NLEmbedding availability: runtime check `#available(macOS 15, *)`

---

### Blocker #2: Session Timeout Semantics (Resolved)

**Decision:** Option B — Session timeout only if window is hidden.

**Behavior:**
- Inactivity timer starts when overlay is **hidden**
- If overlay remains visible: no timeout, even after 8 hours (user is actively viewing)
- Timeout duration: **30 minutes of hidden inactivity** (configurable: 5/15/30/60 min, or never)
- Explicit clear: **Cmd+K** clears message history (not persistent memories)

**Memory Leak Prevention:**
- Hard cap: max 500 turns OR 50,000 tokens per session
- If exceeded: show banner "Session limit reached. Start new session?" + auto-compress oldest turns

**Session Resumption:**
- On overlay reopen (after timeout or app restart): show "Resume session from [date: HH:MM]?" with thumbnail of last 2 messages
- User can "Resume" (restore context) or "New Session" (fresh slate)
- Sessions persisted to MemoryStore as `session_turns` + summary

---

### Blocker #3: Memory Retrieval Performance (Resolved)

**Decision:** Relax target to **100ms p95** (from 50ms).

**Justification:**
- SQLCipher encryption adds ~15% overhead
- BM25 (10-20ms) + vector search (10-30ms) + combining (5-10ms) = 25-60ms baseline
- With encryption: 28-69ms realistic
- **100ms p95 is achievable; 50ms is unrealistic**

**Fallback Behavior:**
- If retrieval exceeds 50ms timeout: return **partial results** (top-K completed so far) instead of empty
- This ensures degraded but functional context injection

**Performance Baseline:**
- Hardware: M1 MacBook Air (8GB RAM)
- Build: Release mode (`swift build -c release`)
- Memory dataset: 1000 test memories
- Test type: Warm start (2nd query, post-app-launch)

---

### Blocker #4: Keychain Password Recovery (Resolved)

**Decision:** Implement automated daily encrypted backups.

**Backup Strategy:**
- **Location:** `~/Library/Application Support/FoundationModelRouter/Backups/`
- **Frequency:** Daily at 9 AM local time
- **Retention:** Keep 7 daily backups; auto-prune older
- **Format:** Encrypted JSON (SQLCipher password included in backup, encrypted with master key)
- **First-Launch:** Show prompt: "Backup your memories? [Yes] [Later]" → opens Backup Location folder
- **Manual Export:** Settings → Memory → "Export Memories" + location picker
- **"Reset DB":** Shows clear warning before delete; prompts "Export backup first? [Export] [Delete Anyway] [Cancel]"

**Recovery Path:**
- If Keychain password lost: restore from backup file (prompts for backup location)
- "Forgot password?" → Opens `Backups/` folder; user selects `.backup` file to restore
- App re-encrypts DB with new Keychain password

---

### Blocker #5: Smart Archive Scope (Resolved)

**Decision:** Include Smart Archive in Phase 2.

**Implementation:**
- **"Disposable" Classifier:** Heuristic + Tier 1 (FoundationModels, or Tier 2 fallback)
  - Disposable: Marketing emails, automated alerts, bank notifications, social media digests
  - High-Value: Human-to-human, project updates, decisions, financial documents
- **Storage Strategy:** Soft-delete + 7-day retention
  - Mark email as "disposable" but keep full text for 7 days
  - After 7 days: move to `discard_log` table (metadata only), purge full text
  - User can "Un-discard" within 7 days via Settings → Email → Discarded Items
  - Threshold: Only discard if classifier confidence > 0.90
- **Audit Trail:** Log all discards to `discard_log` (email ID, subject, date, classifier confidence)

**Database Schema Addition:**
```sql
TABLE discard_log (
  id TEXT PRIMARY KEY,
  email_message_id TEXT,
  subject TEXT,
  sender TEXT,
  classified_date INTEGER,
  classifier_confidence REAL,
  discarded_at INTEGER,
  restored_at INTEGER,  -- NULL if not restored
  restoration_reason TEXT
)
```

---

## Phase 2 Workstreams (Finalized)

### Workstream 1: Overlay UI & Chat Interface

**FR-100: Floating Window (NSPanel)**
- Pre-warmed at launch (~70-150ms one-time cost, non-blocking)
- Show in <100ms from Cmd+K hotkey press
- 600px wide, auto-growing 300–600px tall
- Frameless, 12px rounded corners, system dark blur, 95% transparency
- Auto-focus input field on show
- Position memory (saved to UserDefaults)

**FR-110: Chat Experience**
- Messages: role badges (user blue, assistant gray), model attribution ("via Tier 3 Sonnet")
- Rich text: markdown code blocks with syntax highlighting, clickable links
- Routing footer: `"Tier 3 (Sonnet) — code generation detected · ~1,240 tokens"`
- Input: multiline (2–8 rows), Enter to send, Shift+Enter for newline
- Cmd+K in input: clear session (inline confirmation)

**FR-140: Error Handling (Inline, No Modals)**
- Mid-stream errors (401/429/5xx): append badge after last token
- Pre-dispatch errors (offline): banner above input
- Config errors (missing API key): persistent banner below input until resolved
- All errors styled: red text, ⚠️ icon, monospace font

**FR-150: Settings Panel**
- Gear icon (14px) in bottom-right corner
- Tabs: Providers, Routing, Session, Overlay, Memory, Email, Advanced
- All changes save immediately
- Sheet dismisses on click outside

**Deliverables:**
- ChatOverlayView.swift (SwiftUI)
- OverlayWindowController.swift (AppKit NSPanel)
- SessionManager.swift (timeout, explicit clear)
- ErrorPresenter.swift (inline error badges)
- FooterRenderer.swift (routing signal + token count)
- SettingsPanel.swift (tab structure)

---

### Workstream 2: Memory System

**FR-210: Memory Store (Encrypted Database)**
- Backend: GRDB + SQLCipher (AES-256)
- Location: `~/Library/Application Support/FoundationModelRouter/memories.db`
- Encryption: System-locked via Keychain (32-char random key)
- Password stored in Keychain: `"FoundationModelRouter.MemoryDBPassword"`
- Lazy initialization: DB opened on first memory extraction (not at app launch)

**FR-220: Search & Retrieval**
- Hybrid search: BM25 (GRDB FTS5) + vector (VecturaKit, NLEmbedding 512-dim)
- Score combine: rank-based normalization, weighted 0.5/0.5
- Latency: ≤100ms p95 (with SQLCipher encryption overhead)
- Fallback: BM25-only if vector search unavailable (timeout > 50ms)
- Extraction: 6 categories (fact, decision_context, relationship_network, project, preference, constraint)

**FR-230: Context Injection & Compression**
- Pre-routing retrieval (≤50ms timeout, async non-blocking)
- Tier-aware budget:
  - Tier 1: 200 tokens
  - Tier 2: 500 tokens
  - Tier 3: 1000 tokens
  - Tier 4: 2000 tokens
- Compression: Triggered on downward tier jump; uses Tier 1 (or Tier 2 fallback) to summarize oldest turns into ≤200 tokens
- Fallback (if Tier 1/2 unavailable): hard truncation of oldest turns

**FR-240: Memory Browser UI**
- Settings → Memory tab
- View all memories, sorted by date/category/relevance
- Search (full-text + vector)
- Edit confidence/relevance/category
- Delete memories
- Export/backup (encrypted JSON)
- Re-embed (force re-embedding if model changes)

**Deliverables:**
- MemoryExtractor.swift (extraction, confidence/relevance scoring)
- MemoryStore.swift (GRDB+SQLCipher CRUD, schema)
- VectorIndexManager.swift (VecturaKit wrapper, hybrid search)
- ContextInjector.swift (tier-aware injection, compression)
- MemoryBrowser.swift (SwiftUI settings UI)

---

### Workstream 3: Smart Email Integration

**FR-310: Gmail Connection (OAuth2)**
- Scope: `https://www.googleapis.com/auth/gmail.readonly` (read-only)
- Tokens stored in Keychain: `FoundationModelRouter.GmailAccessToken` + refresh token
- Disconnect: clears tokens, preserves memories
- Settings → Email: "Connect Gmail" → browser OAuth flow → auto-capture

**FR-320: Email Fetching**
- Sync frequency: **Every 15 minutes** (configurable in Settings)
- History lookback: **Last 180 days** (6 months, configurable 7–365 days)
- Incremental sync: only fetch new emails since last sync (Gmail date filter)
- Deduplication: By Gmail messageId + content hash (simple for Phase 2)
- Batch processing: 50 emails max per sync (to avoid rate limits)

**FR-330: Smart Archive Classifier**
- Classify emails: Disposable vs. High-Value
- Disposable: marketing, automated alerts, bank statements, social digests
- High-Value: human-to-human, project updates, financial docs, decisions
- **Primary:** Tier 1 (FoundationModels) with structured prompt
- **Fallback:** Heuristic (regex + keyword matching if Tier 1 unavailable)
- **Confidence threshold:** Only discard if > 0.90 (high certainty)

**FR-340: Email Memory Extraction**
- 5 categories: action_item, reference, social, financial, administrative
- Per-category extraction via Tier 1 or heuristic
- Confidence scoring (0–1)
- Deduplication: messageId + content hash

**FR-350: Gmail Sync Manager**
- Sync on-demand (user clicks "Sync now" in Settings)
- Scheduled sync: Every 15 min (background, non-blocking)
- Sync window: 9 AM–9 PM local time (configurable)
- Max duration: 5 min per sync (cancel remaining if exceeds)
- Display: Last sync time, count of new memories, error messages

**Deliverables:**
- GmailAuthenticator.swift (OAuth2 flow, token refresh)
- GmailFetcher.swift (REST API, incremental sync)
- EmailClassifier.swift (Disposable/High-Value heuristic + Tier 1)
- EmailMemoryExtractor.swift (5-category extraction)
- GmailSyncManager.swift (scheduling, state machine)
- EmailSettingsView.swift (SwiftUI Gmail connection UI)

---

### Workstream 4: Session & Network Management

**FR-400: Session Lifecycle**
- Timeout: **30 min of window-hidden inactivity** (configurable: 5/15/30/60 min, or never)
- Timer starts when overlay is hidden; pauses when visible
- Hard cap: max 500 turns or 50,000 tokens per session
- Clear context: Cmd+K clears message history (not persistent memories)
- Persist: Session saved to MemoryStore on timeout/clear/app termination
- Resume: On overlay reopen, show "Resume session from [date: HH:MM]?" + preview of last 2 messages

**FR-410: Connectivity Monitoring**
- NWPathMonitor: monitors .satisfied (online), .unsatisfied (offline), .requiresConnection (lossy)
- Dedicated queue: `DispatchQueue(label: "network-monitor", qos: .utility)`
- Callbacks: trigger offline/online UI updates on main thread

**FR-420: Offline Queue**
- Storage: MemoryStore `offline_queue` table (up to 20 queries)
- On offline query: show banner "⚠️ No internet" with "Use Tier 1 now" or "Queue for later"
- Queue display: Settings → Memory → "Offline queue" (list pending queries, delete option)

**FR-430: Auto-Dispatch on Reconnection**
- When connectivity resumes: auto-dispatch queued queries in sequence
- Rate limiting: max 5 concurrent, 10 req/min (respect Anthropic rate limits)
- Exponential backoff: 1s, 2s, 4s, 8s, max 60s between retries (max 3 retries per query)
- Responses prepended: `"[Sent while offline — no conversation context]"`
- Memory injection: still applies (retrieve context from MemoryStore)

**FR-440: App Lifecycle**
- Launch: Restore window position, init MemoryStore, init ConnectivityMonitor, pre-warm overlay
- Foreground/background: Pause/resume async tasks, save session
- Termination: Save session state, compact MemoryStore
- Next launch: Clean slate (session not persisted across restarts)

**Deliverables:**
- SessionStore.swift (in-memory session context, timeout tracking)
- ConnectivityMonitor.swift (NWPathMonitor wrapper)
- OfflineQueueManager.swift (queue storage, dispatch orchestration)
- AppDelegate.swift (app lifecycle, launch/foreground/background/terminate)

---

### Workstream 5: Testing & Quality Assurance

**Unit Tests (>85% Memory System coverage)**
- MemoryExtractor: extraction accuracy per category, confidence scoring, deduplication
- MemoryStore: CRUD, encryption, schema validation, query performance (<100ms)
- VectorIndexManager: index rebuild, retrieval accuracy, timeout fallback
- SessionManager: timeout trigger, explicit clear, context preservation
- EmailClassifier: classification accuracy (F1 > 0.75 per category), confidence scoring
- ConnectivityMonitor: state transitions, reachability checks

**Integration Tests**
- End-to-end query flow: input → memory retrieval → routing → provider dispatch → streaming → display
- Tier switch: history compression, context fitting, footer indicator
- Offline scenario: queue storage, auto-dispatch, offline badge
- Email sync: fetch → classify → extract → memory storage → retrieval in next query
- Session resume: session list, resume selection, context restoration

**UI Tests**
- Overlay: hotkey invocation (<100ms), window positioning, input focus, Escape dismissal
- Message rendering: role badges, syntax highlighting, links, code blocks, model attribution
- Error badges: 401/429/5xx display, retry countdowns, Settings links
- Settings: tab navigation, API key entry, hotkey rebinding, Email connection
- Memory browser: search, filter, sort, delete, export

**Performance Tests**
- Overlay responsiveness: hotkey → visible <100ms (10x runs, p95)
- Memory retrieval: ≤100ms p95 (with 1000 memories)
- Vector index rebuild: <5s from 1000 memories
- Email sync: <30s for 50 emails (classify + extract)
- Baseline hardware: M1 MacBook Air (8GB RAM), release build, warm start

**Test Infrastructure**
- XCTest framework
- Mock providers: MockGmailAPI, MockFoundationModels, MockConnectivityMonitor
- Test database: in-memory SQLite (no encryption)
- Async test support: XCTestExpectation, async/await polling

**Deliverables:**
- Tests/MemoryTests/ (Extractor, Store, VectorIndex, ContextInjector)
- Tests/OverlayTests/ (ChatUI, ErrorPresenter, FooterRenderer, Settings)
- Tests/EmailTests/ (Classifier, SyncManager)
- Tests/SessionTests/ (SessionManager, ConnectivityMonitor)
- Tests/IntegrationTests/ (End-to-end flows)
- Tests/PerformanceTests/ (Latency benchmarks)

---

## Cross-Cutting Concerns

### FR-600: Error Handling

**Provider errors (inline badges):**
- 401 (auth failure): `"⚠️ Authentication failed — check API key in Settings"` + persistent Settings banner
- 429 (rate limit): `"⚠️ Rate limited — retrying in Xs"` + single auto-retry after delay
- 5xx (server error): `"⚠️ Provider error — response incomplete"` + no retry

**Memory errors:**
- Vector index unavailable: fallback to BM25-only search
- MemoryStore locked: show "Memory store unavailable" banner, disable memory features
- Encryption error: show password prompt + "Forgot password?" link to backup

**Email errors:**
- OAuth token expired: show "Gmail connection expired — reconnect in Settings"
- Gmail API error: log + skip sync, show "Email sync failed, retry later"
- Classification timeout: skip extraction, count as partial success

---

### FR-610: Logging & Diagnostics

**Routing Decision Logging (Enabled by Default):**
- Log: component, function, timestamp, tier selected, routing signals, confidence
- Exclude: query text, email content, API responses (privacy)
- Storage: MemoryStore `debug_logs` table
- Retention: Auto-prune after 7 days
- Settings: Advanced → Logging Level (off, error, warning, info, debug)

**Diagnostic Export:**
- Settings → Advanced → "Export diagnostics"
- Includes: recent logs, app version, system info, memory store stats
- User can share for bug reports

---

### FR-620: Settings Persistence

**UserDefaults keys:**
- `sessionTimeoutMinutes` (default: 30)
- `windowFrameRect` (NSRect)
- `hotkeyString` (string representation)
- `emailSyncFrequencyMinutes` (default: 15)
- `emailHistoryLookbackDays` (default: 180)
- `loggingLevel` (0–4, default: 2 = info)
- `crossSessionHistoryEnabled` (default: true)
- `advancedSettingsExpanded` (default: false)

**Keychain storage:**
- `FoundationModelRouter.MemoryDBPassword` (Keychain)
- `FoundationModelRouter.GmailAccessToken` (Keychain)
- `FoundationModelRouter.GmailRefreshToken` (Keychain)
- `FoundationModelRouter.AnthropicAPIKey` (Keychain)
- `FoundationModelRouter.OpenAIAPIKey` (Keychain)

---

## Package.swift Updates

```swift
// Add new dependencies:
dependencies: [
  .package(url: "https://github.com/rryam/VecturaKit.git", .exact("1.0.0")),
  .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.0.0"),
  // SQLCipher integrated via GRDB
]

// Update targets:
targets: [
  // Phase 1 targets (unchanged)
  .target(name: "Router", ...),
  .target(name: "Models", ...),
  .target(name: "Providers", ...),
  .target(name: "API", ...),

  // Phase 2 targets
  .target(
    name: "Memory",
    dependencies: ["Models", "Providers", "GRDB", "VecturaKit"],
    path: "Sources/Memory"
  ),
  .target(
    name: "Overlay",
    dependencies: ["Models", "Providers", "Memory", "Session"],
    path: "Sources/Overlay"
  ),
  .target(
    name: "Email",
    dependencies: ["Models", "Memory"],
    path: "Sources/Email"
  ),
  .target(
    name: "Network",
    dependencies: ["Models"],
    path: "Sources/Network"
  ),
  .target(
    name: "Session",
    dependencies: ["Models", "Memory", "Network"],
    path: "Sources/Session"
  ),

  // Test targets
  .testTarget(name: "MemoryTests", dependencies: ["Memory", "Models"]),
  .testTarget(name: "OverlayTests", dependencies: ["Overlay", "Providers"]),
  .testTarget(name: "EmailTests", dependencies: ["Email", "Models"]),
  .testTarget(name: "SessionTests", dependencies: ["Session", "Memory"]),
  .testTarget(name: "IntegrationTests", dependencies: ["Overlay", "Memory", "Email", "Session"]),
  .testTarget(name: "PerformanceTests", dependencies: ["Memory", "Network"]),
]
```

---

## Critical Implementation Notes

### macOS 26 Handling

All references to FoundationModels must use `#available(macOS 26, *)`:

```swift
// FoundationModelsProvider.swift
if #available(macOS 26, *) {
  // Use FoundationModels
} else {
  // Tier 1 unavailable; route to Tier 2
}

// MemoryExtractor.swift
if #available(macOS 26, *) {
  // Use FoundationModels for extraction
} else {
  // Fallback to heuristic + Tier 2
}
```

### NLEmbedding Graceful Degradation

```swift
// MemoryStore.swift
if #available(macOS 15, *) {
  let embedding = try? NLEmbedding.sentenceEmbedding(for: memory.content)
  // Store embedding in memory_embeddings table
} else {
  // NLEmbedding unavailable; use BM25-only search
}
```

### Actor Isolation

All Phase 2 components must use actor isolation:

```swift
actor MemoryStore { }
actor MemoryExtractor { }
actor OfflineQueueManager { }
actor ContextInjector { }
```

### Email Sync Scheduling

```swift
// GmailSyncManager.swift
private var syncTimer: Timer?

func startScheduledSync(intervalMinutes: Int) {
  syncTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(intervalMinutes * 60), repeats: true) { _ in
    Task { await self.sync() }
  }
}
```

---

## Success Criteria (Phase 2 Complete)

- ✅ Overlay window opens in <100ms from hotkey
- ✅ Full query flow: input → memory retrieval → routing → provider → streaming → display
- ✅ Memory extraction & retrieval integrated (pre-routing)
- ✅ Email sync fetches every 15 min, 180-day lookback
- ✅ Smart Archive classifier with soft-delete + 7-day retention
- ✅ Session timeout only when window hidden; resumable across app restarts
- ✅ Offline queue: ≤20 queries, auto-dispatch on reconnection with exponential backoff
- ✅ All errors displayed inline (no modals)
- ✅ History compression on downward tier jump
- ✅ Logging enabled by default, configurable in Advanced Settings
- ✅ Advanced Settings UI with all configuration options
- ✅ Test coverage >85% Memory System, >70% critical paths
- ✅ Build succeeds with no warnings
- ✅ Performance baselines: <100ms overlay, ≤100ms p95 memory retrieval, email sync <30s
- ✅ Keychain password recovery via automated daily backups
- ✅ Cross-session history resumable (save/restore session summaries)
- ✅ Ready for Phase 3 (app packaging, macOS integration, performance optimization)

---

## Estimated Timeline

| Workstream | Hours | Parallelizable | Start | End |
|-----------|-------|----------------|-------|-----|
| 1. Overlay UI | 50–70 | Partial (after Session) | Week 1 | Week 3 |
| 2. Memory System | 80–100 | Sequential (Store → Index) | Week 1 | Week 4 |
| 3. Email Integration | 60–80 | Depends on Memory | Week 2 | Week 4 |
| 4. Session & Network | 30–40 | Parallel | Week 1 | Week 3 |
| 5. Testing | 50–60 | Throughout | Week 2 | Week 6 |
| **Total** | **270–350** | **With parallel: 4–6 weeks** | — | — |

---

## Phase 2 Ready for Kickoff ✅

All blockers resolved. All decisions finalized. Ready to spin up 5 parallel workstreams.

**Next Step:** Create GitHub issues/tasks for each workstream and assign sub-agents.

