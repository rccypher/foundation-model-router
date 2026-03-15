# Phase 2 Outline — Foundation Model Router

**Scope:** UI, Memory System, Email Integration, Session Management, Testing  
**Estimated Effort:** 4-6 weeks with parallel sub-agent work  
**Entry Requirements:** Phase 1 complete (✅ Routing + Providers)

---

## Phase 2 Components (5 Workstreams)

### 1️⃣ OVERLAY UI — Floating Window & Chat Interface

**Dependencies:** Phase 1 routing, providers, ResponseStreamer  
**Complexity:** High (AppKit + SwiftUI integration)

#### Requirements Addressed
- FR-006a: Session end on 30min timeout or Cmd+K explicit clear
- FR-031: Routing explanation footer with signal labels & token count
- FR-033: Unified error presentation (inline, no modals)
- FR-034: Cold-start responsiveness (<100ms overlay show time)
- FR-032: Inline error badges (auth, rate limit, 5xx, offline)

#### Deliverables

**Sources/Overlay/ChatOverlayView.swift** (SwiftUI)
- Main chat UI: message list + input field + footer
- Inline token counter, status messages
- Syntax highlighting for code blocks
- Message bubbles with model attribution

**Sources/Overlay/OverlayWindowController.swift** (AppKit)
- NSPanel floating window (fork Sidekick architecture)
- Keyboard shortcut handling (Cmd+K, Escape)
- Pre-warmed window at app launch
- Position memory (last location)
- Transparency & visual polish

**Sources/Overlay/SessionManager.swift**
- Session timeout (30min configurable)
- Explicit clear (Cmd+K) → clears history only
- Session context encapsulation
- Auto-cleanup

**Sources/Overlay/ErrorPresenter.swift**
- Inline error badge rendering
- Auth failure (401) persistent banner below input
- Rate limit (429) with retry countdown
- Server error (5xx), network offline messages
- Non-modal, persistent until next turn

**Sources/Overlay/FooterRenderer.swift**
- Routing signal labels: "code generation detected", "multi-step reasoning", "long query", "sensitive domain", etc.
- Format: `"Tier 3 (Sonnet) — code generation detected · ~1,240 tokens"`
- History compression indicator: `"History compressed for Haiku"`

#### Decisions Needed
- Window appearance (blur, opacity, accent color)?
- Keyboard shortcuts beyond Cmd+K?
- Message retention UI (scroll history)?
- Settings button location/access?

---

### 2️⃣ MEMORY SYSTEM — Extraction, Storage, Retrieval, Injection

**Dependencies:** Phase 1 (tokenization, FoundationModels for Tier 1)  
**Complexity:** Very High (ML extraction, encrypted storage, vector search)

#### Requirements Addressed
- FR-025: History compression using Tier 1 on downward tier jump
- FR-024: Memory retrieval pre-routing (≤50ms) informing tier selection
- FR-020–FR-023: Persistent memory store with categorization
- FR-034: Async, non-blocking memory retrieval + lazy VecturaKit init

#### Deliverables

**Sources/Memory/MemoryExtractor.swift** (Core)
- Extract facts, decisions, relationships, projects from each turn
- Category taxonomy: `fact`, `decision_context`, `relationship_network`, `project`, `preference`, `constraint`
- Relevance scoring (0–1)
- Confidence scoring (0–1)
- Timestamp + source (query/response)
- Use FoundationModels Tier 1 + heuristics for extraction

**Sources/Memory/MemoryStore.swift** (GRDB + SQLCipher)
- Persistent encrypted database (SQLCipher, password-protected by default)
- Tables:
  - `memories` (id, category, content, relevance, confidence, created_at, updated_at)
  - `memory_embeddings` (memory_id, embedding [512-dim float])
  - `memory_relations` (memory_id_a, memory_id_b, relation_type, strength)
  - `offline_queue` (query, created_at, dispatched_at) — for offline mode
  - `sessions` (id, created_at, ended_at, summary)
  - `session_turns` (id, session_id, role, content, memory_ids_referenced, created_at)
- Lazy initialization: DB opened on first memory operation
- CRUD operations: create, read, update, delete, search
- Encryption at rest using SQLCipher with user-configurable password

**Sources/Memory/VectorIndexManager.swift** (VecturaKit wrapper)
- In-memory vector index for fast cosine similarity retrieval
- Lazy initialization: rebuilt on first query (not at app launch)
- Index rebuild from GRDB on app launch (async, deferred)
- Hybrid search: BM25 (keyword) + vector (semantic)
- Top-K retrieval with relevance filtering
- Thread-safe via actor

**Sources/Memory/ContextInjector.swift** (Expansion)
- Retrieve relevant memories pre-dispatch (≤50ms timeout)
- Tier-aware context injection: Tier 1 minimal, Tier 4 maximum
- Format retrieved memories into system prompt addendum
- Compression heuristic: if retrieved context > 20% of tier's budget, trigger summarization
- Fallback on timeout: proceed without context
- Offline queue dispatch: omit session context, prepend `[Sent while offline — no conversation context]`

**Sources/Memory/MemoryBrowser.swift** (SwiftUI UI)
- Settings panel: view all memories, delete, re-categorize, re-score
- Search memories (full-text + vector)
- Timeline view of memories
- Export/backup option

**Tests/MemoryTests/** (Comprehensive)
- MemoryExtractor: test fact/decision/relationship extraction
- MemoryStore: CRUD, encryption, query performance
- VectorIndexManager: index rebuild, retrieval accuracy
- ContextInjector: timeout behavior, tier-aware formatting, offline queue

#### Decisions Needed
- Encryption password strategy (user passphrase vs. device-locked)?
- Memory retention policy (auto-delete after N days)?
- Categorization algorithm weights (heuristic vs. ML)?
- Vector embedding dimension & model (NLEmbedding 512-dim default)?
- Offline queue retention (20 queries max, configurable)?

---

### 3️⃣ EMAIL INTEGRATION — Gmail Fetching & Classification

**Dependencies:** Phase 1 (FoundationModels for classification)  
**Complexity:** High (OAuth2, async fetching, classification)

#### Requirements Addressed
- FR-018–FR-020: Extract memories from Gmail, classify by category
- FR-021: Email memory categorization (action_item, reference, social, financial, administrative)
- FR-022: Relevance scoring for email memories
- FR-023: Opt-in sync frequency (never, daily, weekly, on-demand)

#### Deliverables

**Sources/Email/GmailAuthenticator.swift** (OAuth2)
- Google OAuth2 flow via browser
- Credential storage in Keychain
- Scope: `https://www.googleapis.com/auth/gmail.readonly`
- Refresh token handling

**Sources/Email/GmailFetcher.swift** (Gmail REST API)
- Fetch recent emails (last 7 days by default, configurable)
- List labels, threads, messages
- Thread-based context (full conversation threading)
- Async URLSession wrapper
- Batch fetching for performance
- Caching of recent fetch timestamps

**Sources/Email/EmailClassifier.swift** (FoundationModels + heuristic)
- Classify email by category: action_item, reference, social, financial, administrative
- Extract key facts from email body
- Confidence scoring
- Use Tier 1 for lightweight classification + regex heuristics
- Fallback: heuristic only if FoundationModels unavailable

**Sources/Email/EmailMemoryExtractor.swift** (Most novel)
- Per-category extraction pipeline:
  - **action_item**: extract deadline, owner, task description
  - **reference**: extract key links, statistics, sources
  - **social**: extract relationship context, event info
  - **financial**: extract amounts, dates, account info
  - **administrative**: extract doc names, meeting times
- Relevance scoring: recency, category importance, query frequency
- Deduplication across syncs

**Sources/Email/GmailSyncManager.swift** (Orchestration)
- Sync on-demand or scheduled (daily/weekly/never)
- Track sync state: last_sync_at, next_sync_at
- Incremental sync: only new emails since last_sync
- Background sync option (non-blocking)
- Sync status display in Settings

**Sources/Settings/EmailSettingsView.swift** (SwiftUI)
- Connect Gmail account (OAuth flow)
- Sync frequency (never/on-demand/daily/weekly)
- Disconnect option
- Last sync timestamp

**Tests/EmailTests/** 
- GmailFetcher: mock API responses
- EmailClassifier: category prediction accuracy
- EmailMemoryExtractor: per-category extraction correctness
- GmailSyncManager: deduplication, state management

#### Decisions Needed
- Sync frequency defaults (daily, weekly, on-demand)?
- Email history retention (how many days to sync)?
- Privacy: store full email bodies or abstracts only?
- Deduplication strategy (content hash vs. messageId)?

---

### 4️⃣ SESSION & PERSISTENCE MANAGEMENT

**Dependencies:** Memory system, Overlay UI  
**Complexity:** Medium

#### Requirements Addressed
- FR-006a: Session timeout (30min default, user-configurable)
- FR-012: Persist conversation history per session, optionally across sessions
- FR-026: Offline queue (queued queries when no network)
- FR-034: VecturaKit lazy initialization

#### Deliverables

**Sources/Session/SessionStore.swift**
- In-memory session context (messages, metadata)
- Session ID, created_at, last_activity_at
- Timeout trigger at 30min inactivity (configurable: 5/15/30/60 min or never)
- Persist session to MemoryStore on explicit clear or timeout

**Sources/Network/ConnectivityMonitor.swift** (NWPathMonitor)
- Real-time connectivity state tracking
- WiFi vs. cellular vs. offline detection
- Triggers online/offline UI updates

**Sources/Network/OfflineQueueManager.swift**
- Queue up to 20 queries when offline
- Store in MemoryStore `offline_queue` table
- Auto-dispatch when connectivity resumes
- Dispatch without session context (prepend `[Sent while offline…]`)
- Per-query dispatch timestamp

**Sources/App/AppDelegate.swift** (macOS app lifecycle)
- App launch: pre-warm overlay window, lazy-load memory system
- Foreground/background: session timeout tracking
- Connectivity change: offline queue dispatch
- App termination: save session state

#### Decisions Needed
- Session history persistence default (on/off)?
- Cross-session history access (UI to resume old sessions)?
- Offline queue UI feedback (progress, retry count)?

---

### 5️⃣ TESTING & INTEGRATION

**Dependencies:** All other Phase 2 components  
**Complexity:** High

#### Test Categories

**Unit Tests** (isolated component behavior)
- MemoryExtractor: extraction accuracy for each category
- EmailClassifier: classification F1 score per category
- TokenCounter: token estimation accuracy vs. actual
- SessionManager: timeout behavior
- ConnectivityMonitor: state transitions

**Integration Tests** (multi-component flows)
- End-to-end query flow: input → routing → memory retrieval → provider dispatch → streaming → overlay display
- Tier switch mid-conversation: history compression, context fitting
- Offline scenario: queue storage, async dispatch, offline badge display
- Email sync: fetching → classification → memory extraction → retrieval
- Session timeout: explicit clear vs. auto-timeout

**UI Tests** (SwiftUI + AppKit)
- Overlay window open/close/position
- Message rendering (code blocks, links, error badges)
- Input field focus + hotkey triggering
- Settings panel navigation
- Memory browser search

**Performance Tests**
- Overlay responsiveness (<100ms show time)
- Memory retrieval latency (target ≤50ms)
- VecturaKit index rebuild time
- Email sync batch performance

#### Test Infrastructure

**Tests/Shared/MockProvider.swift**
- Deterministic mock responses for testing
- Configurable latency/error injection
- Pre-recorded SSE streams

**Tests/Shared/TestMemoryStore.swift**
- In-memory SQLite for tests (no encryption)
- Seed data helpers

**Tests/Integration/** 
- Full-flow test scenarios
- Connectivity simulation
- Time mocking for session timeouts

---

## Phase 2 Workstream Dependencies

```
Workstream 1 (Overlay UI)
  ├─ ResponseStreamer ✅ (Phase 1)
  ├─ APIClient ✅ (Phase 1)
  ├─ SessionManager (Phase 2-4)
  └─ ErrorPresenter ↓

Workstream 2 (Memory System)
  ├─ FoundationModels ✅ (Phase 1)
  ├─ TokenCounter ✅ (Phase 1)
  ├─ MemoryStore ↓
  ├─ VecturaKit (new dependency)
  └─ ContextInjector ✅ (Phase 1 scaffold)

Workstream 3 (Email Integration)
  ├─ MemoryExtractor ← (Workstream 2)
  ├─ GmailAuthenticator
  ├─ EmailClassifier (uses FoundationModels ✅)
  └─ GmailSyncManager

Workstream 4 (Session & Offline)
  ├─ MemoryStore ← (Workstream 2)
  ├─ ConnectivityMonitor
  └─ OfflineQueueManager

Workstream 5 (Testing)
  ├─ All of 1-4
  └─ Requires Mocks (Workstream 1-4)
```

**Critical Path:** Workstream 2 (Memory) → Workstream 3 (Email) → Workstream 4 (Session)
**Parallelizable:** Workstream 1 (Overlay) can run mostly in parallel with 2-4

---

## Package.swift Updates Needed

Add new dependencies:
```swift
.package(url: "https://github.com/rryam/VecturaKit", from: "1.0.0"),
.package(url: "https://github.com/groue/GRDB.swift", from: "6.0.0"),
.package(url: "https://github.com/sqlcipher/sqlcipher", from: "4.5.0"),
.package(url: "https://github.com/apple/swift-foundation", from: "1.0.0"),  // for Foundation models
```

New targets:
```swift
.target(name: "Memory", dependencies: ["Models", "Providers", "GRDB", "VecturaKit"])
.target(name: "Overlay", dependencies: ["Models", "Providers", "Memory"])
.target(name: "Email", dependencies: ["Models", "Memory"])
.target(name: "Network", dependencies: ["Models"])
.target(name: "Session", dependencies: ["Models", "Memory", "Network"])
```

---

## Questions for User Input

Before starting Phase 2, clarify:

1. **Encryption Strategy**
   - Passphrase-protected memory database, or system-locked?
   - Force passphrase on first launch, or optional?

2. **Email Sync Defaults**
   - Sync on launch? Daily? Weekly? On-demand only?
   - Email history lookback (7 days, 30 days, all time)?

3. **Session Behavior**
   - Should "30min inactivity timeout" apply only when overlay is closed, or even while visible?
   - Allow cross-session history resume, or always start fresh?

4. **Settings UI Depth**
   - Full routing signal customization, or simplified tier thresholds?
   - Advanced memory store options (retention policy, re-scoring), or hidden?

5. **Battery-Aware & Low-Power Mode** (FR-027)
   - Implement in Phase 2, or defer to Phase 3?

6. **Offline Queue Behavior**
   - Auto-dispatch when online, or show toast asking user to retry?

7. **Privacy/Logging**
   - Log routing decisions (queries excluded)? Store logs?

---

## Estimated Task Breakdown

| Workstream | Components | Estimated Hours | Parallelizable |
|-----------|-----------|-----------------|-----------------|
| 1. Overlay UI | ChatOverlayView, WindowController, SessionManager, ErrorPresenter, Footer | 40–60 | Partial (after Session) |
| 2. Memory System | MemoryExtractor, Store, VectorIndex, ContextInjector, Browser | 60–80 | Sequential (Store → Index) |
| 3. Email Integration | Gmail Auth, Fetcher, Classifier, Extractor, SyncManager | 40–60 | Depends on Memory |
| 4. Session & Offline | SessionStore, ConnectivityMonitor, OfflineQueue, AppDelegate | 20–30 | Parallel with others |
| 5. Testing | Unit, integration, UI, performance tests | 40–50 | Throughout |
| **Total** | | **200–280 hours** | With parallel work: 4–6 weeks |

---

## Success Criteria (Phase 2 Complete)

✅ Overlay window opens in <100ms  
✅ Full query flow: input → routing → provider → streaming display  
✅ Memory extraction & retrieval integrated with routing (FR-024)  
✅ Email sync working with memory storage  
✅ Session timeout and offline queue functional  
✅ All inline errors displayed correctly (no modals)  
✅ History compression on downward tier jump  
✅ Test coverage >70% critical paths  
✅ Build succeeds with no warnings  
✅ Ready for Phase 3 (macOS app packaging, full feature refinement)

