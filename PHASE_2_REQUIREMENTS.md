# Phase 2 Requirements — Foundation Model Router

> UI, Memory System, Email Integration, Session Management & Testing

**Version:** 2.0 (Draft for Refinement)
**Entry Point:** Phase 1 Complete (Routing Engine + Provider Integration)
**Target Completion:** 4–6 weeks with parallel sub-agent work

---

## Overview

Phase 2 transforms the routing engine and provider layer into a complete macOS application with:
1. **Floating overlay UI** for natural interaction
2. **Persistent memory system** with vector search for contextual awareness
3. **Gmail integration** to extract actionable memories from email
4. **Offline capabilities** with automatic query queueing
5. **Comprehensive test suite** covering all components

This document specifies requirements (FR-XXX) for each workstream, dependencies, and decision points requiring user input.

---

## Workstream 1: Overlay UI — Floating Window & Chat Interface

### Overview
A minimal, always-available Siri-like interface via floating NSPanel, invoked by keyboard shortcut. Displays conversations with real-time token streaming, inline errors, and routing explanations.

### Requirements

#### FR-100: Floating Window (AppKit NSPanel)

**FR-101:** The overlay window shall be an `NSPanel` with these properties:
- Floats above all windows (Style: `.floating`)
- No title bar, no window controls
- Frameless, rounded corners (12px radius)
- Blurred background effect (system dark blur)
- Transparency: 95% (5% opacity gap for depth)
- Width: 600px (configurable 500–800px in Settings)
- Height: auto-growing 300–600px based on content
- Initial position: screen center, remembered on reopens
- Never fullscreen; never minimizes to dock

**FR-102:** Keyboard invocation:
- Primary hotkey: **Cmd+K** (customizable in Settings)
- Secondary hotkey: **Cmd+Shift+A** (alternative, app-defined)
- Hotkey binding via `NSEvent.addGlobalMonitorForEvents(matching:handler:)`
- Requires Accessibility permission (prompt on first launch if needed)
- Escape dismisses overlay without clearing context
- Window shows in <100ms from hotkey press (FR-034)

**FR-103:** Window lifecycle:
- Pre-warmed at app launch: `NSPanel` created but hidden (zero performance cost visible)
- On hotkey press: show window, auto-focus input field
- On Escape: hide window (preserve session context)
- On Cmd+K in input field: triggers explicit session clear (see FR-120)
- On 30min inactivity (configurable): auto-hide + clear session (see FR-121)
- Window repositioning: remember last frame rect in UserDefaults, restore on reopen

**FR-104:** Visual polish:
- Input field placeholder: `"Ask anything..."`
- Subtle shadow under window (shadow radius: 20px)
- Window border: 0.5px subtle gray divider on top
- Rounded corners respected in all views
- Smooth animations: fade in/out (0.15s), slide transitions (0.2s)

#### FR-110: Chat UI — Message Display

**FR-111:** Message list (ScrollView):
- Messages displayed top-to-bottom, newest at bottom
- Each message is a bubble with:
  - **Role badge**: user (right-aligned blue pill) or assistant (left-aligned gray pill)
  - **Content**: word-wrapped plaintext
  - **Code blocks**: syntax highlighting (language auto-detect via fences)
  - **Links**: underlined, clickable (open in browser)
  - **Model attribution**: small text `"via Tier 3 (Sonnet)"` in light gray on assistant messages
- Message padding: 12px internal, 8px between messages
- Scroll behavior: auto-scroll to newest on new message arrival
- Scrollback preserved during session (max 50 turns shown, older hidden but accessible)

**FR-112:** Input field (TextField):
- Multiline, expandable (min 2 rows, max 8 rows)
- Placeholder text, subtle separator line below
- Send button: icon (paper plane, 14px) or text ("Send")
- Keyboard shortcuts:
  - **Enter/Return**: submit query
  - **Shift+Enter**: newline in input
  - **Cmd+K**: explicit session clear (show confirmation inline)
  - Auto-focus on window show

**FR-113:** Footer — Routing explanation + metadata:
- Always visible below message list
- Format: `"Tier 3 (Sonnet) — code generation detected · ~1,240 tokens"`
- Components:
  - Tier number + model name (bold)
  - Primary signal label (see FR-130 for label set)
  - Approximate token count for latest response
- Color: system secondary label (lighter gray)
- Font size: 11px, monospace (SF Mono)
- On history compression: footer shows `"Tier 2 (Haiku) — long query detected · history compressed for Haiku"`

**FR-114:** Loading states:
- Streaming in progress: animated dots (`"Streaming..."`), message area shows tokens as they arrive
- Cancellation UI: hovering over streaming message shows `"Cancel" (Cmd+C)` button
- User can press Cmd+C or click Cancel to stop streaming

#### FR-120: Session Management (Overlay-level)

**FR-121:** Session timeout:
- Default: 30 minutes of overlay inactivity
- Configurable via Settings: 5, 15, 30, 60 minutes, or "Never"
- Inactivity measured from last query submission, not from overlay dismissal
- Timeout triggers on:
  - Next overlay open attempt after timeout expires, OR
  - User navigates to Settings and returns to overlay (if timeout passed)
- Behavior on timeout: in-memory session context cleared, overlay opens fresh
- No "resume session?" prompt shown
- Session history persisted to MemoryStore before clearing (see FR-200)

**FR-122:** Explicit clear (Cmd+K):
- User presses Cmd+K while focused in overlay
- Shows inline confirmation: `"Clear conversation? (Cmd+K again to confirm, Esc to cancel)"`
- Second Cmd+K confirms: clears in-memory history
- Esc cancels: keeps history
- Persistent memories unaffected (FR-200 persists before clear)

#### FR-130: Routing Explanation Footer (FR-031 expansion)

**FR-131:** Signal labels (display-friendly names):
- `"trivial query"` — token count < 50, no special markers
- `"code generation detected"` — code fence, programming keywords
- `"code explanation detected"` — code present but natural language query (no generation)
- `"multi-step reasoning detected"` — math, logic, philosophy, complex analysis
- `"long query detected"` — token count > 200
- `"creative writing detected"` — fiction, poetry, creative keywords
- `"sensitive domain"` — legal, medical, financial keywords present
- `"multi-part query"` — multiple independent sub-questions
- `"conversational"` — small talk, follow-up within recent context

**FR-132:** Confidence indicator (optional enhancement):
- If routing confidence < 0.7, append `"(uncertain tier choice)"`
- Example: `"Tier 2 (Haiku) — long query detected (uncertain tier choice) · ~450 tokens"`

**FR-133:** History compression indicator:
- On tier downgrade with history compression (FR-025):
  - Footer shows: `"Tier 2 (Haiku) — long query detected · history compressed for Haiku"`
  - Prepend: `"ℹ History compressed to fit context window"` as subtle banner above message list
  - Banner dismisses on next new message arrival

#### FR-140: Error Presentation (Unified, Inline)

**FR-141:** Error badge locations:
- **Mid-stream errors** (401, 429, 5xx): append error badge after last token received
  - `⚠️ Request stopped — authentication failed. Check API key in Settings.`
  - `⚠️ Rate limited — retrying in 10s`
  - `⚠️ Provider error — response may be incomplete.`
- **Pre-dispatch errors** (offline, tier unavailable): show as inline banner above input
  - `⚠️ No internet connection — use Tier 1 now, or queue query`
  - `⚠️ Tier 1 unavailable — proceeding with Tier 2`
- **Config errors** (missing API key): persistent banner below input field until resolved
  - `⚠️ Anthropic API key not configured — add in Settings`
  - Banner styled as orange/warning color, with "Settings" link

**FR-142:** Error styling:
- Text color: system red (0.85 opacity)
- Icon: `⚠️` emoji or SF Symbol `xmark.circle.fill`
- Font: 11px system font, regular weight
- Padding: 8px horizontal, 6px vertical
- No animation, no sound

**FR-143:** Error lifecycle:
- Inline errors (mid-stream): persist until next query replaces response
- Banner errors (pre-dispatch): dismiss on successful next query
- Config errors: persist until Settings resolves the issue
- User cannot dismiss errors manually (no X button)

**FR-144:** Special error: Offline mode:
- When `NWPathMonitor` reports offline AND query requires cloud tier:
  - Show banner: `⚠️ No internet connection`
  - Two actions: "Use Tier 1 now" (button), "Queue for later" (text link)
  - If user clicks "Use Tier 1 now": route immediately to on-device, ignore auto-routing
  - If user clicks "Queue for later": store query in offline queue, show `"Query queued — will send when connected"`
  - On reconnect: auto-dispatch queued queries (see FR-260)

#### FR-150: Settings Panel (Stub)

**FR-151:** Settings access:
- Gear icon (14px) in bottom-right corner of overlay
- Click opens Settings as a sheet/popover (not full window)
- Tab structure:
  - **Providers** — API key configuration for each tier
  - **Routing** — Signal weights, tier thresholds, battery-aware toggle
  - **Session** — Timeout duration, cross-session history toggle
  - **Overlay** — Window size, hotkey, appearance, blur effect
  - **Memory** — Encryption password, storage location, export/backup
  - **Email** — Gmail auth, sync frequency, history lookback
  - **Advanced** — Logging level, cache clearing, diagnostic info

**FR-152:** Settings closure behavior:
- Clicking outside Settings sheet dismisses it
- Any changes save immediately (no Save button)
- Returning to overlay preserves session context

---

## Workstream 2: Memory System — Persistent Extraction & Retrieval

### Overview
A multi-layer memory system: extraction from conversation turns, persistent encrypted storage, vector-based semantic search, and context injection into future queries. Enables tier selection informed by relevant memories and preserves continuity across sessions.

### Requirements

#### FR-200: Memory Extraction (MemoryExtractor)

**FR-201:** Extraction triggers:
- After every assistant response received (turn-level)
- After explicit user action: "Save this fact" button (optional)
- Extraction is non-blocking, async background task
- Timeout: 5s per extraction; if exceeds, skip silently

**FR-202:** Category taxonomy:
| Category | Definition | Examples |
|----------|-----------|----------|
| `fact` | Objective information, data points, references | "User's project deadline is March 20", "API endpoint is /v1/users" |
| `decision_context` | Decisions made, rationale, trade-offs | "Chose Sonnet over Haiku for code review due to quality", "Decided to defer authentication refactor" |
| `relationship_network` | People, teams, collaborations, interactions | "Alice leads backend team", "Bob is PM for feature X" |
| `project` | Projects, initiatives, deliverables, scope | "Building real-time dashboard", "Q2 roadmap includes auth upgrade" |
| `preference` | User preferences, stylistic choices, constraints | "Prefers functional programming", "Dislikes verbose error messages" |
| `constraint` | Limitations, rules, non-negotiables | "Can't modify legacy API", "Max budget $50k for this feature" |

**FR-203:** Extraction method:
- **Primary:** Use Tier 1 (FoundationModels) with structured prompt + @Generable macro
  - Prompt: `"Extract [category] facts from this conversation turn. Return JSON array with {content: string, confidence: 0–1, relevance: 0–1}"`
  - Timeout: 2s per extraction call
- **Fallback:** Heuristic regex extraction (if Tier 1 unavailable)
  - Keywords + regex patterns for each category
  - Lower confidence scores (0.3–0.6)
- **Output:** Array of `{category, content, confidence: 0–1, relevance: 0–1, source: "query"|"response", timestamp}`

**FR-204:** Confidence & relevance scoring:
- **Confidence:** Extractor's certainty this is a real fact (0–1)
  - 0.9–1.0: Direct quote or explicit statement
  - 0.7–0.9: High-probability inference
  - 0.5–0.7: Reasonable but uncertain extraction
  - <0.5: Heuristic-only, low reliability
- **Relevance:** Likelihood this memory will be useful in future queries (0–1)
  - 1.0: Critical info (names, dates, deadlines, project scope)
  - 0.7–1.0: Important context (decisions, constraints, relationships)
  - 0.3–0.7: Supporting detail (rationale, preferences)
  - <0.3: Incidental information (greeting, pleasantries)
- Scoring based on: term frequency, position in turn, category importance, temporal recency

**FR-205:** Deduplication:
- On extraction, check MemoryStore for similar existing memories (BM25 > 0.8 or vector similarity > 0.85)
- If found: update relevance/confidence of existing memory (keep oldest created_at)
- If not found: insert as new memory

#### FR-210: Memory Store (Persistent Encrypted Database)

**FR-211:** Storage backend:
- **Framework:** GRDB (Swift database layer)
- **Encryption:** SQLCipher (AES-256)
- **Location:** `~/Library/Application Support/FoundationModelRouter/memories.db`
- **Lazy initialization:** Database file created on first memory extraction, not at app launch
- **Password:** User-configurable (set on first launch, optional passphrase or system-locked)

**FR-212:** Schema:

```sql
TABLE memories (
  id TEXT PRIMARY KEY,
  category TEXT NOT NULL,  -- fact, decision_context, etc.
  content TEXT NOT NULL,
  confidence REAL,  -- 0-1
  relevance REAL,   -- 0-1
  source TEXT,      -- "query" or "response"
  source_turn_id TEXT,
  created_at INTEGER,  -- unix timestamp
  updated_at INTEGER,
  last_referenced_at INTEGER
)

TABLE memory_embeddings (
  memory_id TEXT PRIMARY KEY REFERENCES memories(id),
  embedding BLOB,  -- 512-dim float array (SQLCipher binary)
  embedding_model TEXT,  -- "NLEmbedding-512"
  created_at INTEGER
)

TABLE memory_relations (
  id TEXT PRIMARY KEY,
  memory_id_a TEXT REFERENCES memories(id),
  memory_id_b TEXT REFERENCES memories(id),
  relation_type TEXT,  -- "related_to", "contradicts", "supports", "prerequisite_for"
  strength REAL,  -- 0-1, confidence in relation
  created_at INTEGER
)

TABLE sessions (
  id TEXT PRIMARY KEY,
  created_at INTEGER,
  ended_at INTEGER,
  ended_reason TEXT,  -- "timeout", "explicit_clear", "app_terminated"
  turn_count INTEGER,
  summary TEXT  -- optional compressed summary for archival
)

TABLE session_turns (
  id TEXT PRIMARY KEY,
  session_id TEXT REFERENCES sessions(id),
  turn_index INTEGER,
  role TEXT,  -- "user" or "assistant"
  content TEXT,
  model_used TEXT,  -- "Tier 1 (on-device)", "Tier 3 (Sonnet)", etc.
  memory_ids_referenced TEXT,  -- JSON array of referenced memory IDs
  token_count INTEGER,
  created_at INTEGER
)

TABLE offline_queue (
  id TEXT PRIMARY KEY,
  query_text TEXT,
  tier_override INTEGER,  -- NULL or 1/2/3/4 if user manually set
  created_at INTEGER,
  dispatched_at INTEGER,
  dispatch_error TEXT,
  dispatch_response_id TEXT REFERENCES session_turns(id)
)
```

**FR-213:** CRUD operations:
- **Create:** `insert(memory: Memory)` — deduplicates, computes embedding
- **Read:** `get(id:)`, `queryByCategory(category:)`, `searchFreetext(query:)`
- **Update:** `update(memory:)` — updates confidence/relevance, timestamp
- **Delete:** `delete(id:)`, `deleteOlderThan(days:)` for retention policies
- **Search:** Hybrid BM25 + vector search via VectorIndexManager (see FR-220)

**FR-214:** Encryption configuration:
- **Default:** No password (system-locked via Keychain)
  - Password stored in Keychain as `"FoundationModelRouter.MemoryDBPassword"`
  - Auto-generated 32-char random password on first launch
- **Alternative:** User-configurable passphrase
  - Settings: "Use custom passphrase" toggle
  - Prompt: Set passphrase on first use or change in Settings
  - Password hashing: PBKDF2 (GRDB + SQLCipher built-in)
- Queries fail with decryption error if wrong password provided

**FR-215:** Performance:
- Index on `memories(category, relevance DESC, updated_at DESC)` for category + ranking queries
- Index on `session_turns(session_id, turn_index)` for session reconstruction
- Lazy loading: embedding BLOB loaded only when needed
- Query timeout: 2s for sync operations, 5s for background reindexing

#### FR-220: Vector Index Manager (VecturaKit)

**FR-221:** Index lifecycle:
- **Lazy initialization:** NOT built at app launch (FR-034 requirement)
- **First query:** On first memory retrieval request, rebuild index from all memories in MemoryStore
- **Rebuild timing:** Asynchronous, non-blocking, can be triggered manually via Settings
- **Incremental updates:** After new memory extraction, add new embedding to index (not full rebuild)

**FR-222:** Embedding generation:
- **Model:** Apple `NLEmbedding` with default model (iOS 18+, macOS 15+)
  - Dimension: 512-dim float vector
  - Sentence-level embeddings (max 512 tokens per memory)
- **Storage:** Computed once, stored in `memory_embeddings` table at rest
- **VecturaKit integration:** Pass pre-computed embeddings via `insert(id:text:embedding:)` overload
- **Version pinning:** VecturaKit must be pinned to exact commit (FR-001 note on package pinning)

**FR-223:** Search algorithm:
- **Hybrid search:** BM25 (keyword) + vector (semantic) combined
- **Process:**
  1. BM25 ranking on memory content (built-in FTS5 in GRDB)
  2. Vector similarity ranking via VecturaKit cosine similarity
  3. Weighted combine: `score = 0.4 * bm25_rank + 0.6 * cosine_similarity`
  4. Apply relevance filter: filter out memories with `relevance < 0.2`
  5. Top-K retrieval: return top 5–10 memories by combined score

**FR-224:** Query timeout and fallback:
- Target latency: ≤50ms for retrieval (including index access + combining scores)
- Timeout: 50ms; if exceeds, return empty results and log (do not error)
- Fallback: If vector index unavailable, use BM25-only search

#### FR-230: Context Injection (ContextInjector expansion)

**FR-231:** Pre-routing retrieval:
- On every query submission:
  1. Extract query intent + relevant keywords
  2. Initiate memory retrieval in background (≤50ms timeout)
  3. Proceed to routing while retrieval happens asynchronously
  4. If retrieval completes before dispatch: inject into system prompt
  5. If retrieval incomplete at dispatch time: proceed without context (not an error)

**FR-232:** Tier-aware context injection:
- Retrieved memories formatted differently per tier:
  - **Tier 1 (on-device):** Max 200 tokens of injected context
    - Format: `"Recent facts: fact1; fact2; fact3"`
    - Only highest-confidence facts (>0.8)
  - **Tier 2 (Haiku):** Max 500 tokens
    - Format: Compact bullet-list with category tags
  - **Tier 3 (Sonnet):** Max 1000 tokens
    - Format: Detailed structured context with relations
  - **Tier 4 (Opus):** Max 2000 tokens
    - Format: Full memory graph with all relations and metadata
- Budget calculated: `tier_context_limit * 0.2` (20% of tier's budget reserved for context)

**FR-233:** System prompt addendum:
```
---
# Relevant Context (from memory)

[Formatted memories based on tier budget]

---
```

**FR-234:** History compression (on downward tier jump):
- **Trigger:** User manually overrides to lower tier, or auto-routing downgrades
- **Check:** If accumulated session history > target tier's context window (minus output budget):
  1. Use Tier 1 to summarize oldest turns (excluding 3 most recent) into ≤200-token summary
  2. If Tier 1 unavailable: truncate oldest turns directly (hard fallback)
  3. Replace old turns in session with summary block
  4. Keep 3 most recent turns verbatim
- **UI feedback:** Footer shows `"history compressed for Haiku"` on next response
- **Example:**
  - Original: 15 turns (5,000 tokens total), Haiku limit: 200k
  - Compression: Turns 1–12 → 200-token summary, Turns 13–15 kept verbatim
  - Result: Reduced to ~500 tokens, fits in Haiku window

#### FR-240: Memory Browser UI (Settings Panel)

**FR-241:** Memory management interface:
- Accessible via Settings → Memory tab
- Display: sortable list of all memories
- Columns: Category, Content (preview), Confidence, Relevance, Created date, Actions
- Sorting: by date, category, relevance, confidence
- Search: full-text + vector search (same as runtime retrieval)
- Filters: by category, date range, confidence threshold

**FR-242:** Memory actions:
- **View full:** Click memory → expand to full content
- **Edit:** Click edit → re-score confidence/relevance, re-categorize
- **Delete:** Confirm and remove memory + embeddings + relations
- **Re-embed:** Force recomputation of embedding (if model changes)
- **View relations:** Show linked memories and relation types

**FR-243:** Export & backup:
- **Export:** Export all memories as JSON (unencrypted)
- **Backup:** Manual backup to encrypted JSON file (prompt for location)
- **Restore:** Import memories from backup (with deduplication)
- **Prune:** Delete memories older than N days (configurable)

---

## Workstream 3: Email Integration — Gmail Memory Extraction

### Overview
Optional email integration: fetch recent Gmail, classify into categories, extract actionable memories, and make those memories available for context injection and tier selection.

### Requirements

#### FR-300: Gmail Authentication (OAuth2)

**FR-301:** OAuth2 flow:
- Scope: `https://www.googleapis.com/auth/gmail.readonly` (read-only)
- User clicks "Connect Gmail" in Settings → Email tab
- Browser opens Google login, user authenticates
- Redirect → app captures auth code → exchange for access + refresh token
- Tokens stored in Keychain: `"FoundationModelRouter.GmailAccessToken"` and refresh token

**FR-302:** Token refresh:
- Access token cached locally, used until expiration
- On 401 from Gmail API: refresh token → get new access token
- Refresh token rotated by Google; app stores new refresh token
- If refresh fails (token revoked): show "Gmail connection expired — reconnect in Settings"

**FR-303:** Disconnect:
- User clicks "Disconnect Gmail" in Settings → confirms → clears tokens from Keychain
- Does NOT delete previously fetched email memories (user can prune separately)

#### FR-310: Gmail Fetching (GmailFetcher)

**FR-311:** Fetch operation:
- Triggered by:
  - Manual "Sync now" button in Settings
  - Scheduled sync (if enabled in settings)
  - App launch (if daily sync enabled)
- Fetches emails from last 7 days (default, configurable 1–30 days in Settings)
- Queries Gmail API with label filter: `is:unread` OR `is:starred` OR date-based filter
- Rate limit: 100 requests/sec shared quota; app batches to avoid exceeding

**FR-312:** Email retrieval details:
- **Per email:** Fetch full message body (plain text + HTML)
- **Threads:** Expand threads to full conversation (all messages in thread)
- **Metadata:** From, To, Subject, Date, Labels, Snippet
- **Attachments:** Note presence (filename, size), do NOT download bodies
- **Parsing:** Extract plain text from HTML; handle HTML entities

**FR-313:** Incremental sync:
- Track `last_sync_at` timestamp in Settings
- On sync: only fetch emails newer than `last_sync_at` (Gmail date filter: `after:2026-03-15`)
- Full resync: available as manual option in Settings (refetch all, with deduplication)
- Caching: store `messageId` + hash of content; detect duplicates across syncs

**FR-314:** Sync status:
- Display in Settings: `"Last synced: 2 hours ago (45 emails)"`
- During sync: progress spinner + `"Syncing... (12/50 emails)"`
- On error: show brief error message (auth failure, network offline, rate limit)

#### FR-320: Email Classification (EmailClassifier)

**FR-321:** Classification categories:
| Category | Definition | Keywords |
|----------|-----------|----------|
| `action_item` | Tasks, TODOs, requests requiring response | "action required", "please", "deadline", "by Friday" |
| `reference` | Links, data, resources, documentation | "see attached", "check this", "https://", "documentation" |
| `social` | Personal communication, relationship context | "hope you're well", "coffee", "looking forward", sender is known contact |
| `financial` | Money, budgets, invoices, costs | "$", "invoice", "payment", "refund", "budget" |
| `administrative` | Org structure, meetings, logistics | "meeting scheduled", "calendar invite", "attendees", "location" |

**FR-322:** Classification method:
- **Primary:** Use Tier 1 (FoundationModels) with lightweight prompt:
  - `"Classify this email into one of: action_item, reference, social, financial, administrative. Return JSON {category, confidence: 0–1}"`
  - Timeout: 2s per email
- **Fallback:** Heuristic regex + keyword matching (if Tier 1 unavailable)
  - Match keywords from each category
  - Select highest-scoring category
  - Confidence: 0.5–0.8 (lower for heuristic-only)
- **Output:** `{category, confidence: 0–1, keywords_matched: [...]}`

**FR-323:** Confidence threshold:
- If confidence < 0.5: skip memory extraction for this email (too uncertain)
- If confidence 0.5–0.7: extract with lower relevance score (0.3–0.5)
- If confidence > 0.7: extract as normal relevance (0.6–1.0)

#### FR-330: Email Memory Extraction (Per-Category Pipeline)

**FR-331:** Per-category extraction prompts:

- **action_item:**
  - Extract: Task description, deadline (if present), owner/assignee, priority
  - Example output: `{task: "Review PR #123", deadline: "2026-03-22", owner: "Alice", priority: "high"}`

- **reference:**
  - Extract: Key links, data points, statistics, document names
  - Example: `{links: ["https://..."], key_data: ["API endpoint: /v1/users"], document: "Q2 Roadmap v3"}`

- **social:**
  - Extract: Relationship context, event info, sentiment
  - Example: `{person: "Bob", context: "colleague on backend team", event: "coffee next week", sentiment: "friendly"}`

- **financial:**
  - Extract: Amounts, dates, categories (expense, invoice, budget)
  - Example: `{amount: "$15,000", type: "invoice", date: "2026-03-15", description: "Q1 consulting"}`

- **administrative:**
  - Extract: Meeting time/date, attendees, location, doc references
  - Example: `{meeting: "Sprint Planning", date: "2026-03-17T10:00Z", attendees: ["Alice", "Bob"], location: "Zoom"}`

**FR-332:** Extraction method:
- **Primary:** Tier 1 with category-specific structured prompt (timeout: 2s)
- **Fallback:** Heuristic extraction (regex for dates, amounts, links)
- **Storage:** Extract results become memory entries, scored with email's confidence

**FR-333:** Deduplication:
- Across email syncs: track email `messageId` + hash of extracted content
- If same email synced twice: update relevance (recency boost), don't create duplicate memory
- Across multiple emails: if similar extracted content (BM25 > 0.8), merge and boost relevance

#### FR-340: Gmail Sync Manager (Orchestration)

**FR-341:** Sync state machine:
```
[Idle] --"Sync Now" click--> [Fetching]
                                 |
                          [Classifying] (per email)
                                 |
                          [Extracting] (per email)
                                 |
                          [Storing] (to MemoryStore)
                                 |
                            [Done] --> [Idle]
                                 |
                            [Error] --> [Idle]
```

**FR-342:** Scheduled sync (if enabled):
- Option in Settings: `"Auto-sync: never, on-demand, daily, weekly"`
- Default: on-demand (user clicks "Sync now")
- If daily/weekly: runs in background, doesn't block UI
- Sync window: 9 AM local time (configurable)
- Max duration: 5 minutes (if exceeds, cancel remaining emails)

**FR-343:** Sync completion:
- On success: update `last_sync_at`, show count of new memories added
- On partial failure: show message `"Synced 45/50 emails (5 failed)"`
- On full failure: show error + retry button
- Sync logs: stored in MemoryStore `sync_logs` table (optional, for debugging)

#### FR-350: Email Settings UI

**FR-351:** Email Settings tab (SwiftUI):
- **Connection status:**
  - If not connected: "Gmail not connected" + "Connect" button
  - If connected: `"Connected as user@gmail.com"` + "Disconnect" button
- **Sync frequency:** Dropdown (Never / On-demand / Daily / Weekly)
- **History lookback:** Slider or dropdown (1–30 days, default 7)
- **Last synced:** Display `"Last synced: 2h ago (45 emails imported)"`
- **Manual sync button:** "Sync now" (disabled during active sync, shows spinner + progress)
- **Advanced options** (collapsed):
  - Resync all emails (clears dedup cache, re-fetches all)
  - Delete all email memories (confirm)
  - Category weights / extraction thresholds (expert only)

---

## Workstream 4: Session & Offline Management

### Overview
Session lifecycle (timeout, explicit clear), network connectivity monitoring, and offline query queueing. Enables the app to remain useful without internet and preserve work until reconnection.

### Requirements

#### FR-400: Session Store (In-Memory)

**FR-401:** Session context:
- Unique session ID (UUID)
- Created timestamp
- Last activity timestamp (updated on every query)
- Current tier (may change via routing or manual override)
- In-memory message list (role + content)
- Metadata: total tokens used, message count

**FR-402:** Session lifecycle:
```
[New] --user submits query--> [Active]
         |                       |
         +--(auto timeout)-------+--> [Expired/Cleared]
         |                       |
         +--(explicit Cmd+K)-----+
         |
      [Clear: Persist to MemoryStore, wipe memory, ready for new session]
```

**FR-403:** Timeout mechanism:
- Track `last_activity_timestamp` (updated on every query dispatch)
- Check every 1 minute: if `now - last_activity > session_timeout_setting`:
  - Persist session to MemoryStore (save turns + summary)
  - Clear in-memory messages
  - Next overlay open: starts fresh session
- Timeout setting from Settings (5/15/30/60 min or never)

#### FR-410: Connectivity Monitoring (NWPathMonitor)

**FR-411:** Network state tracking:
- Use `NWPathMonitor` (Network framework)
- Monitor states: `.satisfied` (online), `.unsatisfied` (offline), `.requiresConnection` (lossy)
- Track interface type: WiFi, cellular, wired, unknown
- Updates published to `@Published` property for SwiftUI binding

**FR-412:** Connectivity changes:
- On `.unsatisfied` → `.satisfied` (reconnection):
  - Trigger offline queue dispatch (see FR-430)
  - Update UI: hide offline banner, show "reconnected" toast (2s)
- On `.satisfied` → `.unsatisfied` (disconnection):
  - Update UI: show offline banner
  - New queries can be queued
  - Retry button appears for in-flight queries

**FR-413:** Reachability checks:
- Periodically ping known reachable endpoint (e.g., Apple's connectivity check)
- Timeout: 3s
- Used to distinguish "network down" from "DNS failure"

#### FR-420: Offline Queue (Non-blocking query storage)

**FR-421:** Queue behavior:
- When user submits query while offline:
  - Show options: `"⚠️ No internet — [Use Tier 1 now] [Queue for later]"`
  - "Use Tier 1 now": Route immediately to on-device, ignore tier routing
  - "Queue for later": Store query in offline_queue table, show confirmation
- Queue capacity: 20 queries max
- If full: show `"Offline queue full (20/20) — delete old queued queries or send when connected"`

**FR-422:** Queue storage (MemoryStore):
```sql
TABLE offline_queue (
  id TEXT PRIMARY KEY,
  query_text TEXT,
  tier_override INTEGER,  -- NULL or 1/2/3/4
  created_at INTEGER,
  dispatched_at INTEGER,
  dispatch_error TEXT,
  dispatch_response_id TEXT
)
```

**FR-423:** Queue display:
- Optional: Settings → Memory tab shows "Offline queue" section
- List pending queries: text preview + created date
- User can delete pending queries before dispatch
- On dispatch: show `"Dispatching queued query from [date]..."`

#### FR-430: Offline Queue Dispatch

**FR-431:** Auto-dispatch on reconnection:
- When `NWPathMonitor` reports reconnection:
  1. Query offline_queue table for all pending queries (ordered by created_at ASC)
  2. For each queued query:
     - If tier_override set: use that tier
     - Else: run routing (but WITHOUT session context, see FR-432)
     - Dispatch to provider
     - Store response in session_turns
     - Update offline_queue.dispatched_at + response_id
  3. Show progress: `"Dispatching queued queries (2/3)..."`
  4. On all complete: show summary `"3 queued queries sent"`

**FR-432:** Offline dispatch context (no session):
- Queued queries dispatch WITHOUT prior session context (session may have ended)
- System prompt omits conversation history block
- Prepend response with: `"[Sent while offline — no conversation context]"`
- Example response:
  ```
  [Sent while offline — no conversation context]

  Here's the information you requested about React hooks...
  ```
- Memory injection still applies (FR-231, 232): retrieve context from MemoryStore

**FR-433:** Dispatch error handling:
- If dispatch fails (network error, provider error): store error in offline_queue.dispatch_error
- Show user: `"⚠️ Failed to dispatch queued query from [date]: [error]"`
- Retry button: re-attempt dispatch manually
- Option: delete failed query from queue

#### FR-440: App Lifecycle & Persistence

**FR-441:** App launch:
1. Restore previous window position (NSPanel frame from UserDefaults)
2. Initialize MemoryStore (lazy: only open DB, don't rebuild vector index)
3. Initialize ConnectivityMonitor (monitor network state)
4. Check for pending offline_queue queries:
   - If connectivity available: auto-dispatch queued queries
   - If offline: wait for reconnection, then auto-dispatch
5. Pre-warm overlay window (create NSPanel, hidden)
6. Ready for user interaction

**FR-442:** Foreground/background transitions:
- On app resign active (background):
  - Pause async tasks (memory retrieval, email sync)
  - Save current session to MemoryStore (transactional)
- On app become active (foreground):
  - Resume paused tasks
  - Check for new offline queue dispatches

**FR-443:** App termination:
- On quit:
  - Save current session to MemoryStore
  - Clear in-memory session (if timeout occurred, already saved)
  - Compact MemoryStore (optional VACUUM)
  - Save UserDefaults (window position, settings)
- Next launch: session is gone (not persisted across app restarts by design)

---

## Workstream 5: Testing & Integration

### Overview
Comprehensive test coverage for all Phase 2 components: unit tests, integration tests, UI tests, and performance tests.

### Requirements

#### FR-500: Test Strategy

**FR-501:** Test levels:
- **Unit:** Component in isolation (mocked dependencies)
- **Integration:** Multi-component workflows (real components, mocked external APIs)
- **UI:** SwiftUI + AppKit interaction (view rendering, user input)
- **Performance:** Latency & throughput benchmarks

**FR-502:** Coverage targets:
- Critical path: >80% line coverage
- Memory system: >85% (complex logic)
- Error handling: 100% (all error codes tested)
- Overall: >70%

**FR-503:** Test infrastructure:
- XCTest framework
- Mock providers (MockGmailAPI, MockFoundationModels)
- Test database (in-memory SQLite)
- Async/await test support (XCTestExpectation, wait())

#### FR-510: Unit Tests

**FR-511:** MemoryExtractor tests:
- Extraction accuracy per category (fact, decision, relationship, etc.)
- Confidence scoring (0–1 range, sensible values)
- Deduplication (similar extractions → update existing)
- Heuristic fallback (when Tier 1 unavailable)
- Timeout handling (extraction takes >5s → skip gracefully)

**FR-512:** MemoryStore tests:
- CRUD operations (create, read, update, delete)
- Encryption (database file unreadable without password)
- Query performance (simple queries <100ms)
- Constraint validation (foreign keys, timestamps)
- Backup/restore (export JSON, reimport with dedup)

**FR-513:** VectorIndexManager tests:
- Index rebuild (from MemoryStore → index ready)
- Retrieval accuracy (top-K results relevant to query)
- Hybrid search (BM25 + vector scores combined correctly)
- Timeout behavior (retrieval >50ms → partial results or empty)
- Embedding correctness (NLEmbedding outputs valid 512-dim vectors)

**FR-514:** ContextInjector tests:
- Retrieval async behavior (doesn't block routing)
- Timeout handling (retrieval incomplete → proceed without context)
- Tier-aware formatting (Tier 1 minimal, Tier 4 maximal)
- History compression (on downgrade, oldest turns summarized)
- Offline dispatch (no session context, prepend marker)

**FR-515:** SessionManager tests:
- Timeout trigger (30min inactivity → session cleared)
- Explicit clear (Cmd+K confirmation flow)
- Context preservation across queries (in same session)
- Session isolation (new session = fresh context)

**FR-516:** EmailClassifier tests:
- Classification accuracy per category (F1 score > 0.75)
- Confidence scoring (0–1, reflects accuracy)
- Heuristic fallback (keyword matching)
- Edge cases (short email, mixed categories, malformed HTML)

**FR-517:** ConnectivityMonitor tests:
- State transitions (offline → online → offline)
- Interface detection (WiFi vs. cellular)
- Reachability checks (timeout handling, false positives)

#### FR-520: Integration Tests

**FR-521:** End-to-end query flow:
```
[User input]
  → [Memory retrieval (async)]
  → [Routing (considers memory)]
  → [Provider dispatch]
  → [Streaming response]
  → [Memory extraction]
  → [Session persistence]
```
- Test with real MemoryStore (SQLite in-memory)
- Mock providers
- Assert memory injected into provider prompt
- Assert extracted memories stored correctly
- Assert session turncount incremented

**FR-522:** Tier switch mid-conversation:
- Setup: 10-turn conversation at Tier 3
- Action: User manually switches to Tier 2 (lower)
- Assert: History compressed if needed
- Assert: Tier 2 receives compressed context + 3 recent turns verbatim
- Assert: Footer shows compression indicator
- Assert: Next response from Tier 2

**FR-523:** Offline scenario:
- Setup: Network offline, 3 queued queries
- Action: Submit query → queue it, submit 2 more
- Assert: All 3 stored in offline_queue
- Action: Network comes online
- Assert: 3 queries auto-dispatch in sequence
- Assert: Responses show `[Sent while offline — no conversation context]`

**FR-524:** Email sync workflow:
- Setup: Mock Gmail API with 5 test emails (3 actions, 2 references)
- Action: User clicks "Sync now"
- Assert: 5 emails fetched, classified, extracted
- Assert: 5 memories inserted into MemoryStore
- Assert: Next query retrieves email memories
- Assert: Routing considers email context (tier influenced if many actions found)

**FR-525:** Session timeout:
- Setup: Session with 2 messages, timeout=5 min
- Action: Wait 5 minutes
- Action: User triggers overlay
- Assert: New session (old messages gone)
- Assert: Old session persisted to MemoryStore
- Assert: Can retrieve old session memories via MemoryBrowser

#### FR-530: UI Tests

**FR-531:** Overlay window:
- Hotkey invocation: press Cmd+K → overlay shows in <100ms
- Window positioning: appears at screen center
- Input focus: input field focused on show
- Escape dismissal: press Escape → overlay hides, context preserved
- Message rendering: assistant messages show correctly with model attribution
- Code block syntax highlighting: markdown fenced code highlighted

**FR-532:** Error presentation:
- 401 auth error: inline badge appended, Settings banner shown
- 429 rate limit: inline badge with countdown, auto-retry shown
- 5xx server error: inline badge, partial response retained
- Offline banner: shows when disconnected, disappears on reconnect
- No modals: confirm all errors are inline only

**FR-533:** Settings interaction:
- Navigate to Settings: gear icon click → settings sheet appears
- Tab switching: click tabs, settings preserved
- API key entry: type API key, saves immediately
- Hotkey rebinding: press hotkey, capture works
- Settings closure: click outside → dismissed

**FR-534:** Memory browser:
- Search memories: type query, results appear
- Filter by category: select category, list updates
- Sort by relevance: click column header, sorts
- Delete memory: confirm deletion, memory removed
- Export memories: JSON generated, downloadable

#### FR-540: Performance Tests

**FR-541:** Overlay responsiveness:
- Measure: hotkey press → overlay visible <100ms
- Run 10x, assert all <100ms
- Profile: breakdown show time (window creation, view render, layout)

**FR-542:** Memory retrieval latency:
- Measure: memory retrieval + score combine ≤50ms
- Test with 1000 memories, various query complexities
- Assert: p95 < 50ms
- Assert: p99 < 100ms (rare outliers acceptable)

**FR-543:** Vector index rebuild:
- Measure: rebuild index from 1000 memories <5s
- Measure: incremental add (1 new memory) <100ms
- Assert: linear scaling with memory count

**FR-544:** Email sync throughput:
- Measure: classify + extract 50 emails <30s
- Assert: no UI blocking
- Assert: progress updates every 5 emails

---

## Cross-Cutting Concerns

### FR-600: Error Handling

**FR-601:** Provider errors:
- 401 (auth): inline badge + Settings banner (no tier fallback)
- 429 (rate limit): inline badge + retry countdown + single auto-retry
- 5xx (server): inline badge + no retry
- Network timeout: inline banner + queue option

**FR-602:** Memory system errors:
- Vector index unavailable: fallback to BM25-only
- MemoryStore locked/corrupted: show Settings banner, disable memory features
- Encryption error: show password prompt + "Forgot password?" option (reset option)

**FR-603:** Email errors:
- OAuth token expired: show "Gmail reconnect required" banner
- Gmail API error (5xx): log + skip sync, show "Sync failed, retry later"
- Classification timeout: skip extraction for that email, count as partial success

### FR-610: Logging & Diagnostics

**FR-611:** Optional logging:
- Settings → Advanced → "Logging level" dropdown (off, error, warning, info, debug)
- Logs stored in MemoryStore `debug_logs` table (auto-pruned after 7 days)
- Logs exclude: query text, email content, API responses (privacy)
- Include: component name, function name, timestamp, error code, durations

**FR-612:** Diagnostic export:
- Settings → Advanced → "Export diagnostics"
- Exports: recent logs, app version, system info, memory store stats
- User can paste in bug reports

### FR-620: Settings Persistence

**FR-621:** UserDefaults keys:
- `sessionTimeoutMinutes` (default: 30)
- `windowFrameRect` (NSRect)
- `hotkey` (string representation)
- `memoryEncryptionUsePassphrase` (bool)
- `emailSyncFrequency` (string: "never", "daily", "weekly")
- `loggingLevel` (int: 0–4)

**FR-622:** Keychain storage:
- `FoundationModelRouter.MemoryDBPassword`
- `FoundationModelRouter.GmailAccessToken`
- `FoundationModelRouter.GmailRefreshToken`
- `FoundationModelRouter.AnthropicAPIKey`
- `FoundationModelRouter.OpenAIAPIKey`

---

## Dependencies & Architecture

### Package Updates

Update `Package.swift` to include Phase 2 targets and dependencies:

```swift
dependencies: [
  .package(url: "https://github.com/rryam/VecturaKit.git", .exact("1.0.0")),
  .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.0.0"),
  // SQLCipher integrated via GRDB
]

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
]
```

### Dependency Graph

```
[Models] (Phase 1)
    ↓
[Providers] → [API] (Phase 1)
    ↓            ↓
[Memory] (Phase 2) ← [Session] ← [Network]
    ↓
[Email] (Phase 2)
    ↓
[Overlay] (Phase 2) ← [Session]
    ↓
[Integration Tests]
```

---

## User Input Questions (Decisions Before Implementation)

Address these before Workstream kicks off:

1. **Memory Encryption**
   - [ ] System-locked (password auto-generated, stored in Keychain)
   - [ ] User passphrase (set on first launch, configurable)
   - [ ] Optional (allow unencrypted access option)

2. **Email Sync Defaults**
   - [ ] Never (on-demand only, no auto-sync)
   - [ ] Daily at 9 AM
   - [ ] Weekly on Monday 9 AM
   - [ ] Other: ___________

3. **Email History Lookback**
   - [ ] 7 days (default, configurable in settings)
   - [ ] 30 days (default)
   - [ ] All time (no limit)

4. **Session Timeout Behavior**
   - [ ] Inactivity measured from overlay open (hide or minimize = inactivity)
   - [ ] Inactivity measured from last query (UI visible but idle = inactivity)
   - [ ] Never auto-timeout (explicit clear only)

5. **Cross-Session History**
   - [ ] Always start fresh (no session resume)
   - [ ] Optional: show "Resume session from [date]?" on overlay reopen
   - [ ] Always show session browser (list all past sessions)

6. **Offline Queue Behavior**
   - [ ] Auto-dispatch when online (silent)
   - [ ] Show toast: "3 queued queries sent"
   - [ ] Require user confirmation before dispatch

7. **Battery-Aware Routing (FR-027)**
   - [ ] Implement in Phase 2
   - [ ] Defer to Phase 3

8. **Privacy & Logging**
   - [ ] Log all routing decisions (queries excluded) → stored in MemoryStore
   - [ ] No logging (default, privacy-first)
   - [ ] Logging optional, disabled by default (enable in Settings)

9. **Settings UI Depth**
   - [ ] Simplified: just API keys + sync frequency
   - [ ] Standard: includes tier thresholds, session timeout
   - [ ] Advanced: all options + memory re-scoring, custom extraction weights

10. **Email Deduplication Strategy**
    - [ ] By messageId (Gmail's unique identifier)
    - [ ] By content hash + sender + date
    - [ ] By messageId + content hash (belt-and-suspenders)

---

## Success Criteria (Phase 2 Complete)

- ✅ Overlay window opens in <100ms from hotkey
- ✅ Full query flow: input → routing → memory retrieval → provider → streaming
- ✅ Memory extraction & retrieval integrated (FR-024)
- ✅ Email sync fetches, classifies, extracts, stores
- ✅ Session timeout & offline queue functional
- ✅ All errors displayed inline (no modals)
- ✅ History compression on downward tier jump
- ✅ Test coverage >70% critical paths (>85% memory system)
- ✅ Build succeeds with no warnings
- ✅ Documentation updated (PHASE_2_COMPLETE.md)
- ✅ Ready for Phase 3 (macOS app packaging, refinement)

---

## Appendix: File Structure (Phase 2)

```
Sources/
├── Overlay/
│   ├── ChatOverlayView.swift
│   ├── OverlayWindowController.swift
│   ├── SessionManager.swift
│   ├── ErrorPresenter.swift
│   ├── FooterRenderer.swift
│   └── SettingsPanel.swift
├── Memory/
│   ├── MemoryExtractor.swift
│   ├── MemoryStore.swift
│   ├── VectorIndexManager.swift
│   ├── ContextInjector.swift
│   └── MemoryBrowser.swift
├── Email/
│   ├── GmailAuthenticator.swift
│   ├── GmailFetcher.swift
│   ├── EmailClassifier.swift
│   ├── EmailMemoryExtractor.swift
│   └── GmailSyncManager.swift
├── Session/
│   ├── SessionStore.swift
│   └── SessionManager.swift
└── Network/
    ├── ConnectivityMonitor.swift
    └── OfflineQueueManager.swift

Tests/
├── MemoryTests/
│   ├── MemoryExtractorTests.swift
│   ├── MemoryStoreTests.swift
│   ├── VectorIndexManagerTests.swift
│   └── ContextInjectorTests.swift
├── OverlayTests/
│   ├── ChatOverlayViewTests.swift
│   ├── ErrorPresenterTests.swift
│   └── FooterRendererTests.swift
├── EmailTests/
│   ├── EmailClassifierTests.swift
│   └── GmailSyncManagerTests.swift
├── SessionTests/
│   ├── SessionManagerTests.swift
│   └── ConnectivityMonitorTests.swift
├── IntegrationTests/
│   ├── EndToEndQueryFlowTests.swift
│   ├── TierSwitchTests.swift
│   ├── OfflineQueueTests.swift
│   └── EmailSyncIntegrationTests.swift
└── Shared/
    ├── MockProvider.swift
    ├── TestMemoryStore.swift
    └── TestHelpers.swift
```

---

**Document Status:** Draft for refinement
**Next Step:** User input on 10 decision questions → finalize → begin Workstream implementations
