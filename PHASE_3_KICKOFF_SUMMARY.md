# Phase 3 Kickoff Summary — Personal AI Assistant: Knowledge Graph & Integration

**Status:** ✅ **READY FOR IMPLEMENTATION**
**Date:** 2026-03-16
**Target Completion:** 12-16 weeks
**Critical Path:** RelationshipStore → DocumentIndexer → IntegrationBridge

---

## All Decisions Finalized ✅

### Product Decisions (5/5 Confirmed)

| # | Decision | Your Choice | Impact |
|----|----------|-----------|--------|
| 1 | Computation Model | 100% Local | All processing on Mac; cloud for encrypted backups only |
| 2 | Chat Integration Priority | iMessage + Discord | Phase 3 focus; Slack/Teams deferred to Phase 4 |
| 3 | Document Sources | Google Drive + Local Files | Covers 80% of personal knowledge; Notion deferred to Phase 3.2 |
| 4 | Learning from Feedback | Immediate | Real-time preference updates (no batch delays) |
| 5 | Cloud Sync | Encrypted Cloud Backups | Optional multi-device sync + disaster recovery |

---

## Vision: Personal AI Assistant

By end of Phase 6, you'll have an AI assistant that:

✅ **Understands You**
- Maintains relationship network (people, projects, decisions)
- Learns your communication style (tone, format, emoji usage)
- Knows your constraints (budget, timeline, team)
- Remembers decisions + rationale

✅ **Answers Intelligently**
- Grounds answers in your memory + documents
- Cites sources: "According to ProjectX/Spec.md..."
- Calibrates confidence: high-confidence answers are accurate
- Says "I don't know" when uncertain

✅ **Takes Action Safely**
- Drafts responses before sending
- Suggests calendar blocks, task creation, meeting scheduling
- **All actions require your explicit approval**
- Action history is auditable + reversible

✅ **Integrates Your Tools**
- Monitors iMessage, Discord, email continuously
- Indexes Google Drive + local documents
- Pulls context from all sources automatically
- Works 24/7 in background

✅ **Learns & Improves**
- Feedback updates preferences immediately
- Learns your decision patterns
- Improves style mimicry after 20-30 corrections
- Suggests relevant context based on what you ask about

✅ **Maintains Privacy**
- 100% local computation
- Optional encrypted cloud backups (you control)
- Full data visibility: see + edit + delete all memories
- Zero data to external APIs without opt-in

---

## Phase 3 Scope: Knowledge Graph & Integration

**Goal:** Build knowledge infrastructure + integrate with your communication tools

### Workstream 1: Relationship Network (Knowledge Graph)

**Problem:** Current memory is isolated facts. Need to understand relationships between people, projects, concepts.

**Deliverables:**
1. **RelationshipStore** (~400 lines, Swift actor)
   - Store relationship types: colleague, friend, family, collaborator, mentor
   - Track: interaction history, communication preferences, shared projects
   - Queries: "Get all collaborators on ProjectX", "Find people interested in topic Y"

2. **ConceptNetworkBuilder** (~350 lines)
   - Automatically link related concepts from memories
   - Build relationship graphs: Person → Project → Deliverable → Decision
   - Identify implicit relationships (co-mentioned, temporal proximity)

3. **RelationshipUI** (~200 lines, SwiftUI)
   - View relationships graph visually
   - Edit relationships manually
   - Delete incorrect connections

**Success Criteria:**
- ✅ Store 1000+ relationships across 100+ entities
- ✅ Query latency ≤100ms
- ✅ Infer 80%+ of relationships accurately
- ✅ User can review + edit all relationships

**Dependencies:** Phase 2 ✅ (MemoryStore provides foundation)

**Estimated Effort:** 15-20 hours

---

### Workstream 2: Document Integration

**Problem:** Personal knowledge in Google Drive, local files, notes. Need unified indexing.

**Deliverables:**
1. **DocumentIndexer** (~400 lines)
   - File types: PDF, DOCX, TXT, MD, Google Docs, Google Drive
   - Extract: metadata, sections, key phrases, entities
   - Store to MemoryStore as implicit memories with document references
   - Background indexing (don't block startup)

2. **GoogleDriveConnector** (~300 lines)
   - OAuth2 authentication (reuse Gmail patterns from Phase 2 WS3)
   - List files from specified folders (recursive)
   - Download + index on schedule (daily, user-configurable)
   - Handle: permissions, deleted files, version history

3. **DocumentRetriever** (~300 lines)
   - Answer: "What does the spec say about X?"
   - Return: relevant sections + source document + line numbers
   - Format: "According to ProjectX/Spec.md (lines 45-52): ..."
   - Performance: ≤200ms for 1000+ pages

4. **DocumentUI** (~150 lines, SwiftUI)
   - Index management: add/remove document sources
   - View indexed documents
   - Force re-index if needed
   - See storage usage

**Success Criteria:**
- ✅ Index 1000+ pages from 50+ documents
- ✅ Retrieve relevant sections ≤200ms
- ✅ Source citations in 100% of answers
- ✅ User can see what's indexed

**Dependencies:** Phase 2 ✅ (MemoryStore, Keychain for Google auth)

**Estimated Effort:** 20-25 hours

---

### Workstream 3: iMessage Integration

**Problem:** Personal communication happens in iMessage. Assistant should answer questions there.

**Deliverables:**
1. **iMessageBridge** (~350 lines)
   - Listen to incoming iMessages (macOS only, no iOS privacy issues)
   - Parse: sender, content, timestamp, thread context
   - Send responses (via AppleScript/EventKit, or Messages framework on macOS 15+)
   - Handle: group chats, rich messages, reactions

2. **MessageParser** (~200 lines)
   - Identify: questions vs. statements vs. commands
   - Extract context: thread history, mentions, prior topics
   - Example: "What was that thing we discussed about budgets?" → retrieve from thread

3. **ResponseFormatter** (~150 lines)
   - Format for iMessage (plain text, emoji, no markdown)
   - Use your communication style (learned from past messages)
   - Examples: "Always use emoji", "Prefer bullet points"
   - Keep responses concise (iMessage context)

4. **iMessageSettingsUI** (~100 lines, SwiftUI)
   - Enable/disable iMessage monitoring
   - Set response mode: auto-respond vs. draft only
   - Configure which chats are monitored
   - See chat history for context

**Success Criteria:**
- ✅ Receive questions in iMessage
- ✅ Generate contextually appropriate responses
- ✅ Learn + mimic your iMessage style
- ✅ Handle group chats + threads

**Dependencies:** Phase 2 ✅ (MemoryStore, ContextInjector for memory retrieval)

**Estimated Effort:** 18-22 hours

---

### Workstream 4: Discord Integration

**Problem:** Personal Discord servers (gaming, hobbies, communities). Assistant should monitor + respond.

**Deliverables:**
1. **DiscordBot** (~400 lines)
   - Discord bot using discord.py (Python) or Swift Discord library
   - Listen to configured servers/channels
   - Commands: `@assistant <question>`, `@assistant help`
   - Parse context: channel history, user mentions, thread context

2. **DiscordConnector** (~250 lines)
   - OAuth2 flow for Discord bot installation
   - Server + channel management UI
   - Per-server configuration: which channels monitored, response behavior

3. **DiscordResponseFormatter** (~150 lines)
   - Format for Discord (markdown, embeds, reactions)
   - Use your Discord voice (more casual than iMessage)
   - Respect Discord norms (shorter messages, emoji)
   - Handle mentions + threading

4. **DiscordSettingsUI** (~150 lines, SwiftUI)
   - List connected Discord servers
   - Per-server config: monitored channels, auto-respond vs. draft
   - View bot permissions + status
   - Revoke access to specific servers

**Success Criteria:**
- ✅ Answer questions in Discord servers
- ✅ Respect per-channel configuration
- ✅ Learn Discord-specific communication style
- ✅ Handle threads + mentions correctly

**Dependencies:** Phase 2 ✅ (MemoryStore, ContextInjector)

**Estimated Effort:** 20-25 hours

---

### Workstream 5: Context Summarization & Persistence

**Problem:** Conversations grow long; need to extract key context without losing information.

**Deliverables:**
1. **ConversationSummarizer** (~350 lines)
   - Extract from each conversation: questions asked, decisions made, action items, key facts
   - Persist summaries to MemoryStore
   - Link to source conversation for reference
   - Example: "Meeting with Alice: discussed 3 approaches (A/B/C), decided on C for budget, next: spec out C"

2. **ContextWindow** (~250 lines)
   - Intelligent history compression
   - Keep recent turns verbatim, summarize older context
   - Maintain: decision rationales, action items, unresolved questions
   - Fallback: if summary incomplete, show user option to re-read

3. **ConversationUI** (~150 lines, SwiftUI)
   - View conversation history + summaries
   - See what was extracted as memories
   - Correct summaries if inaccurate
   - Delete old conversation records (with data archival)

**Success Criteria:**
- ✅ Summarize 1000-turn conversations to ≤5KB
- ✅ User review summaries as >95% accurate
- ✅ Enable multi-session coherence
- ✅ Searchable conversation history

**Dependencies:** Phase 2 ✅ (MemoryStore), WS1 (RelationshipStore for context)

**Estimated Effort:** 15-18 hours

---

### Workstream 6: Testing & Documentation (Throughout)

**Deliverables:**
1. **Integration Tests** (~600 lines)
   - Test end-to-end: document indexing → memory storage → retrieval
   - Test: relationship network queries + inference
   - Test: iMessage + Discord message parsing + response generation
   - Test: context summarization accuracy

2. **Performance Tests** (~300 lines)
   - Document indexing: 1000 pages in <5 minutes
   - Relationship queries: ≤100ms for 1000+ relationships
   - Document retrieval: ≤200ms for search
   - Memory retrieval: ≤100ms (Phase 2 baseline)

3. **Documentation** (~500 lines)
   - Phase 3 Architecture Guide
   - Google Drive / Discord setup instructions
   - Troubleshooting guide (indexing issues, sync failures)
   - Privacy & data flow documentation

**Dependencies:** All workstreams

**Estimated Effort:** 15-18 hours

---

## Timeline & Parallelization

**Total Effort:** 118-153 hours (~4 people × 4 weeks OR 1 person × 4 weeks Sonnet agents)

**Parallelizable Workstreams:**
- WS1 (RelationshipStore) can start immediately
- WS2 (DocumentIndexer) can start immediately (independent)
- WS3 (iMessage) can start after WS1 (needs RelationshipStore context)
- WS4 (Discord) can start after WS1
- WS5 (Summarization) depends on WS1 + WS2, can start Week 2
- WS6 (Testing) starts Week 2, runs through completion

**Week-by-week Breakdown:**
- **Week 1:** Start WS1, WS2, WS3 (parallel)
- **Week 2:** Finish WS2, continue WS3, start WS4, begin WS5
- **Week 3:** Finish WS1, WS3, WS4; continue WS5; start WS6
- **Week 4:** Finish WS5, WS6; integration testing, bug fixes
- **Week 5:** Final testing, documentation, performance optimization

---

## Critical Path

**Dependency Chain:**
```
RelationshipStore (WS1)
    ↓
ContextSummarization (WS5) + iMessage/Discord (WS3, WS4)
    ↓
DocumentIndexer (WS2)
    ↓
Integration Testing (WS6)
    ↓
Phase 3 Complete
```

**Critical Path Duration:** ~3-4 weeks (RelationshipStore → ContextSummarization → Integration)

---

## Package.swift Updates ✅

**New Targets:**
- `KnowledgeGraph`: RelationshipStore, ConceptNetworkBuilder
- `DocumentIntegration`: DocumentIndexer, GoogleDriveConnector, DocumentRetriever
- `ChatIntegration`: iMessageBridge, MessageParser, ResponseFormatter
- `DiscordIntegration`: DiscordBot, DiscordConnector, DiscordResponseFormatter
- `Summarization`: ConversationSummarizer, ContextWindow

**New Dependencies:**
- `Foundation` (EventKit for iMessage - built-in)
- `discord.py` or Swift Discord library (for Discord integration)
- Google Drive API SDK (already have from Phase 2 Gmail)

**Test Targets:**
- KnowledgeGraphTests, DocumentIntegrationTests, ChatIntegrationTests, DiscordIntegrationTests, SummarizationTests

---

## Success Criteria (Phase 3 Complete)

### Functional
- ✅ Relationship network: 1000+ entities, ≤100ms queries
- ✅ Document indexing: 1000+ pages, ≤200ms retrieval
- ✅ iMessage monitoring: questions answered in threads
- ✅ Discord bot: commands work, responses contextually appropriate
- ✅ Conversation summarization: key points extracted, linked to memory

### Quality
- ✅ Test coverage >80% (critical paths)
- ✅ Performance: latencies within targets
- ✅ Relationship inference: >80% accuracy
- ✅ Build: zero errors or warnings

### User Experience
- ✅ Documentation complete
- ✅ Setup guides for Google Drive + Discord
- ✅ Settings UI intuitive
- ✅ No data loss on sync failures

---

## Knowledge Graph Architecture

```
┌─────────────────────────────────────────────────────┐
│            Knowledge Graph (Phase 3)                 │
├─────────────────────────────────────────────────────┤
│                                                       │
│  Entities:                                           │
│  - People (colleagues, friends, family)              │
│  - Projects (active, completed, on-hold)             │
│  - Concepts (topics, technologies, decisions)        │
│  - Documents (specs, notes, archives)                │
│  - Communications (emails, messages, meetings)       │
│                                                       │
│  Relationships:                                      │
│  - person → project (role: PM, engineer, stakeholder)│
│  - project → decision (decided: rationale, date)     │
│  - person → person (relationship: colleague, friend) │
│  - concept → concept (related: similar, depends-on)  │
│  - document → entity (references: links to memories) │
│                                                       │
│  Attributes:                                         │
│  - Last interaction (temporal)                       │
│  - Communication preference (style, channel)         │
│  - Status (active, paused, completed)                │
│  - Confidence (inferred vs. explicit)                │
│                                                       │
│  Queries:                                            │
│  - "What is Alice's role on ProjectX?"               │
│  - "What decisions were made about Feature Y?"       │
│  - "Show all projects with budget constraint"        │
│  - "Find documents related to Topic Z"               │
│                                                       │
└─────────────────────────────────────────────────────┘
```

---

## Integration Flow

```
┌──────────────────┐
│  iMessage Chat   │──┐
└──────────────────┘  │
                      ├─→ MessageParser ──→ Context ──→ Memory ──→ Response ──→ Formatter
┌──────────────────┐  │   (extract intent)   Retrieval  Lookup    Generator   (style)
│ Discord Server   │──┤
└──────────────────┘  │
                      │
┌──────────────────┐  │
│  Email (Phase 2) │──┘
└──────────────────┘

┌──────────────────┐
│ Google Drive     │──┐
│ Local Files      │  ├─→ DocumentIndexer ──→ Semantic Search ──→ Memory Store
└──────────────────┘  │   (extract + index)    (vector + BM25)    (link sources)
                      │
                      └─ Auto-scheduled daily (configurable)

┌──────────────────┐
│  All Memories    │  RelationshipStore provides context for all responses
│  + Relationships │
└──────────────────┘
```

---

## Hallucination Prevention (Phase 3)

**Phase 3 Focus:** Ensure all assistant responses are grounded

**Mechanisms:**
1. **Source Tracking:** Every memory/fact links to origin (email, document, explicit user input)
2. **Relationship Confidence:** Inferred relationships marked as such; explicit relationships trusted
3. **Document Citations:** "According to ProjectX/Spec.md, lines 45-52: ..."
4. **Knowledge Gaps:** "I found discussion of X but not specific details on Y"

**Validation:**
- User review of inferred relationships
- Conversation summaries checked for accuracy
- Response grounding tested in Phase 3 WS6

---

## Phase 3 → Phase 4 Handoff

By end of Phase 3, Phase 4 (Learning + Reasoning) can begin:
- ✅ Knowledge graph enables multi-step reasoning (chain of facts)
- ✅ Document indexing provides grounding for answers
- ✅ Chat integration creates feedback loop for learning
- ✅ Relationship network enables context-aware responses

---

## Next Immediate Steps

1. **Finalize Design Docs** → detailed spec per workstream
2. **Set Up Project Structure** → Package.swift + folder layout
3. **Kick Off Workstreams** → spin up Sonnet agents (Week 1, all 6 in parallel)
4. **Weekly Syncs** → review progress, unblock issues, adjust timelines

---

## Questions for Phase 3 Planning

None at this stage — all decisions locked in, dependencies clear, effort estimated.

**Status:** ✅ APPROVED FOR KICKOFF

---

*Generated: 2026-03-16*
*Vision: Personal AI Assistant with Contextual Memory*
*Phase 3: Knowledge Graph + Integration (12-16 weeks)*
*Target: Foundation for Phase 4 Learning + Reasoning*
