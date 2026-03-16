# Foundation Model Router: Long-Term Vision & Roadmap

## Vision Statement

Transform Foundation Model Router into a **personal AI assistant with contextual memory** that:

1. **Understands Context** — Maintains rich contextual memory across all interactions, learning who you are, what you care about, and how to help
2. **Answers Questions** — Provides accurate, grounded answers with confidence calibration (say "I don't know" when uncertain)
3. **Takes Action** — Executes tasks on your behalf in chat, email, documents, and integrated systems
4. **Learns & Adapts** — Improves from each interaction; user can expand capabilities via feature requests
5. **Acts as You** — Responds to communications in your voice/style; maintains your values and preferences
6. **Never Hallucinate** — Robust safeguards prevent making up data; always grounds answers in known information

## Phase Architecture

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    PERSONAL AI ASSISTANT SYSTEM                         │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                           │
│  ┌─────────────────────────────────────────────────────────────────┐   │
│  │ Phase 6: Production & Deployment (Cloud/Local Optimization)     │   │
│  │ - High-scale performance, privacy, cloud sync                   │   │
│  └─────────────────────────────────────────────────────────────────┘   │
│                                  ▲                                       │
│  ┌─────────────────────────────────────────────────────────────────┐   │
│  │ Phase 5: Personal Assistant UI & UX (Delegation Interface)      │   │
│  │ - Natural language delegation, approval workflows, dashboard    │   │
│  └─────────────────────────────────────────────────────────────────┘   │
│                                  ▲                                       │
│  ┌─────────────────────────────────────────────────────────────────┐   │
│  │ Phase 4: Agent Learning & Reasoning (Intelligent Behavior)      │   │
│  │ - Multi-step reasoning, task decomposition, confidence          │   │
│  │ - Hallucination detection, learning from feedback               │   │
│  └─────────────────────────────────────────────────────────────────┘   │
│                                  ▲                                       │
│  ┌─────────────────────────────────────────────────────────────────┐   │
│  │ Phase 3: Advanced Memory & Integration (Knowledge Graph)        │   │
│  │ - Relationship networks, document indexing, chat integration    │   │
│  │ - Email action execution, context summarization                 │   │
│  └─────────────────────────────────────────────────────────────────┘   │
│                                  ▲                                       │
│  ┌─────────────────────────────────────────────────────────────────┐   │
│  │ Phase 2: ✅ COMPLETE — Core Infrastructure                      │   │
│  │ - Routing engine, memory system, email integration, session mgmt│   │
│  │ - Overlay UI, testing framework                                 │   │
│  └─────────────────────────────────────────────────────────────────┘   │
│                                                                           │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## Phase 3: Advanced Memory & Integration (12-16 weeks)

**Goal:** Build knowledge infrastructure for contextual understanding

### 3.1 Relationship Network (Knowledge Graph)

**Problem:** Current memory system stores isolated facts. Need to understand relationships between people, projects, concepts.

**Deliverables:**
- **RelationshipStore** (Swift actor, ~400 lines)
  - Stores relationship types: `colleague`, `friend`, `family`, `collaborator`, `mentor`
  - Attributes: interaction history, communication preferences, shared projects
  - Query: "Get all colleagues in Project X", "Find people interested in topic Y"

- **ConceptNetworkBuilder** (~350 lines)
  - Automatically links related concepts from memory
  - Builds graphs: Person → Project → Deliverable → Decision
  - Identifies implicit relationships (co-mentioned, temporal proximity)
  - Example: `Alice → managed → ProjectX → requires → Feature1 → blocked-by → Decision2`

- **ContextualRetrieval** (~300 lines)
  - Instead of "retrieve memories matching query", returns: Relevant facts + person context + project context
  - Example: "Email from Alice about deadline" returns facts + Alice's role + project state
  - Enables: "Respond to Alice in her preferred style" + "Understand project state"

**Success Criteria:**
- ✅ Store 1000+ relationships across 100+ entities
- ✅ Query latency ≤100ms
- ✅ Relationship inference accuracy >90%

### 3.2 Document Integration

**Problem:** Personal knowledge lives in scattered documents (notes, specs, decisions). Need unified indexing.

**Deliverables:**
- **DocumentIndexer** (~400 lines)
  - File types: .pdf, .docx, .txt, .md, Notion exports, Google Drive
  - Extracts: metadata, section headers, key phrases, entities
  - Stores to MemoryStore as implicit memories with document references
  - Example: "Project Charter for ProjectX" → multiple memories + document link

- **DocumentRetriever** (~300 lines)
  - Answers: "What does the spec say about X?"
  - Returns: Relevant sections + source document + highlights
  - Cites sources: "According to ProjectX/Spec.md, lines 45-52..."

- **SemanticSearch** (~250 lines)
  - Vector search across document corpus
  - Handles: "Tell me about how user auth works" → finds relevant sections from 10 documents
  - Performance: ≤200ms for 1000+ pages

**Success Criteria:**
- ✅ Index 1000+ pages from multiple sources
- ✅ Retrieve relevant sections with <200ms latency
- ✅ Source citations in 100% of answers

### 3.3 Chat Client Integration

**Problem:** Assistant lives in overlay; need to answer questions across chat platforms (Slack, Discord, Teams, iMessage).

**Deliverables:**
- **ChatClientBridge** (~500 lines, modular)
  - Abstraction layer for chat protocols
  - Modules: SlackConnector, DiscordConnector, TeamsConnector, iMessageConnector
  - Bi-directional: read messages → answer questions, send responses

- **MessageParser** (~250 lines)
  - Parse context: thread history, mentions, reactions
  - Extract questions vs. statements
  - Identify: direct questions, requests for action, casual comments

- **ResponseFormatter** (~300 lines)
  - Format responses for platform (Slack threads, Discord embeds, etc.)
  - Use your communication style (learned from past messages)
  - Example: "Use emojis, prefer bullet points, sign responses with emoji" ← learned

**Success Criteria:**
- ✅ Answer questions across 3+ platforms
- ✅ Learn and mimic your communication style
- ✅ Handle context + threading correctly

### 3.4 Email Action Execution

**Problem:** WS3 (Phase 2) classified emails. Phase 3 executes actions on them.

**Deliverables:**
- **EmailActionExecutor** (~350 lines)
  - Recognizes action emails: "Please review X", "Approve if you agree", "RSVP to meeting"
  - Actions: reply with your perspective, schedule meetings, update projects
  - Safety: drafts for approval before sending (your review required)

- **DraftComposer** (~300 lines)
  - Composes email responses based on: your communication style + email context + your preferences
  - Example: Email from boss about deadline → draft response acknowledging, asking for clarifications, proposing timeline
  - Uses your memories: past decisions, project state, your availability

**Success Criteria:**
- ✅ Identify 80%+ of action emails correctly
- ✅ Compose contextually appropriate responses
- ✅ 100% of sent emails require your approval

### 3.5 Context Summarization

**Problem:** Conversations grow long; assistant needs to summarize and extract key context.

**Deliverables:**
- **ConversationSummarizer** (~350 lines)
  - Extract: questions asked, decisions made, action items, key facts
  - Persist summaries to MemoryStore
  - Example: "Our conversation: discussed 3 approaches (A/B/C), decided on C for budget reasons, next step: spec out C"

- **ContextWindow** (~250 lines)
  - Intelligently compress conversation history
  - Keep recent exchange verbatim, summarize older context
  - Maintain: decision rationales, action items, unresolved questions

**Success Criteria:**
- ✅ Summarize 1000-turn conversations to ≤5KB without losing context
- ✅ User review summaries as >95% accurate
- ✅ Stored summaries enable coherent multi-session conversations

---

## Phase 4: Agent Learning & Reasoning (14-18 weeks)

**Goal:** Enable assistant to reason, learn, and calibrate confidence

### 4.1 Multi-Step Reasoning

**Problem:** Current system routes to best model. Need reasoning steps for complex questions.

**Deliverables:**
- **ReasoningEngine** (~400 lines)
  - Plan-step-verify loop:
    1. **Plan:** Break down question into sub-questions
    2. **Step:** Answer each sub-question with relevant memories + documents
    3. **Verify:** Check consistency; flag contradictions
  - Example: "What should our Q2 roadmap be?" →
    - Sub-questions: What is our Q1 status? What are our constraints? What did we decide last sprint?
    - Retrieve answers from memory/documents
    - Verify: "These priorities conflict with decision D3 — need to clarify"

- **ChainOfThought** (~300 lines)
  - Show reasoning steps to user
  - Example: "I'm answering this by: 1) Understanding your current projects, 2) Checking past similar decisions, 3) Considering your stated preferences"
  - Builds trust: user sees your logic

- **ConstraintValidator** (~250 lines)
  - Identify constraints before answering
  - Example: "Budget: $50k, Timeline: Q2, Team: 3 people" ← extract from memory
  - Validate proposed solutions against constraints
  - Example: "That approach costs $80k but your budget is $50k" ← flag violation

**Success Criteria:**
- ✅ Break down complex questions into 3-5 sub-questions
- ✅ Reasoning steps aid user understanding >80% of time
- ✅ Constraint violations caught in 95%+ of cases

### 4.2 Confidence Calibration & Hallucination Prevention

**Problem:** LLMs hallucinate. Need robust safeguards.

**Deliverables:**
- **ConfidenceScorer** (~400 lines)
  - For every answer, compute: `confidence = (grounding_score, source_quality, knowledge_age)`
  - **Grounding Score:** What % of answer is directly from your memory/documents?
    - Example: "Based on your Q1 roadmap (found in ProjectX/Spec.md) you prioritized A, B, C. But I don't have specifics about resource allocation." Grounding: 70%
  - **Source Quality:** Is source reliable? (personal notes vs. official decision)
  - **Knowledge Age:** How recent? (>1 year old = lower confidence)
  - Return: confidence level + explanation

- **HallucinationDetector** (~350 lines)
  - Identify when assistant is inventing:
    - Claiming knowledge not in memory/documents
    - Making up statistics ("Your average response time is X" — not in memory)
    - Overconfident about future (predicting something you said was uncertain)
  - Techniques:
    1. Grounding check: Is every factual claim sourced?
    2. Consistency check: Does it contradict your documented preferences?
    3. Plausibility check: Does it match your past behavior?
  - Example: "You said you always ship by Friday, but this answer assumes Monday deployment" ← flag inconsistency

- **ConfidenceThreshold** (~150 lines)
  - If confidence < 60%: say "I'm not confident about this. Here's what I know, but you should verify..."
  - If confidence < 40%: say "I don't have enough information. I'd need to know X to answer this."
  - Example: "I don't know your preferred cloud provider. Should I assume AWS?" ← ask instead of guessing

**Success Criteria:**
- ✅ Calibrated confidence: 80%+ confidence answers have <10% error rate
- ✅ Hallucination detection catches 90%+ of ungrounded claims
- ✅ User trust increases: fewer surprises, more "I don't know"

### 4.3 Learning from Feedback

**Problem:** Assistant should improve from every interaction.

**Deliverables:**
- **FeedbackCapture** (~250 lines)
  - After each response, user can: "That was helpful", "Partially helpful", "Wrong", "Missing context"
  - Store feedback linked to response + context
  - Example: User says "Wrong" → store: answer, question, context, feedback
  - Build feedback dataset for future improvement

- **PatternLearning** (~350 lines)
  - Identify patterns from feedback:
    - "Responses about X topic are frequently marked 'incomplete' — need to retrieve more context"
    - "When I ask about roadmap, user always wants budget + timeline info too"
    - "I tend to miss context about active projects — should always check project state first"
  - Adjust future behavior: prioritize better context retrieval

- **StyleLearning** (~250 lines)
  - Track your communication patterns:
    - "You always ask 'What are the constraints?' before deciding"
    - "You prefer bullet points over paragraphs"
    - "You want decisions explained with tradeoffs"
  - Adapt responses to your style

**Success Criteria:**
- ✅ Feedback loop: capture 80%+ of interactions
- ✅ Identify 5-10 major patterns per 100 interactions
- ✅ User-noticed improvement: "Better context retrieval" after 50 feedback samples

### 4.4 Task Decomposition & Planning

**Problem:** Complex requests like "Plan our Q2 launch" need decomposition.

**Deliverables:**
- **TaskPlanner** (~400 lines)
  - Input: "Plan our Q2 launch"
  - Output: Task tree
    ```
    Launch Planning
    ├─ Understand current status
    │  ├─ What's in Q1 roadmap?
    │  ├─ What's complete?
    │  └─ What's blocked?
    ├─ Define Q2 scope
    │  ├─ What are Q2 priorities?
    │  ├─ What are constraints? (budget, team, timeline)
    │  └─ Tradeoffs?
    ├─ Create detailed plan
    │  ├─ Dependencies?
    │  ├─ Risks?
    │  └─ Milestones?
    └─ Get approval & commit
    ```
  - Estimate effort per subtask
  - Identify information gaps

- **ExecutionOrchestrator** (~300 lines)
  - Execute task trees: retrieve context, answer subtasks, compile results
  - Handle: subtask failures, rephrase if needed, recursive breakdown
  - Example: "Plan Q2 launch" → breaks into 6 subtasks → retrieves contexts for each → compiles coherent launch plan

**Success Criteria:**
- ✅ Break down complex requests into 5-10 actionable subtasks
- ✅ Identify 80%+ of information gaps before starting
- ✅ Compiled plans feel complete + actionable

---

## Phase 5: Personal Assistant UI & UX (10-14 weeks)

**Goal:** Natural interface for delegation + approval

### 5.1 Delegation Interface

**Problem:** User needs natural way to say "Do this for me" without detailed instructions.

**Deliverables:**
- **DelegationUI** (~400 lines, SwiftUI)
  - Text input: "Respond to the team about our Q2 timeline"
  - Assistant: Shows understanding
    ```
    I'll:
    1. Review your Q2 timeline (from ProjectX/Spec.md)
    2. Check team's recent messages about this
    3. Compose response in your voice
    4. Send to Slack #general

    Ready to proceed?
    ```
  - User: approve / modify / cancel

- **ApprovalWorkflow** (~300 lines)
  - Before taking action: show what assistant will do
  - Actions: reply to email, send message, update calendar, create task
  - Always requires explicit approval (never act without asking)

- **ActionHistory** (~250 lines)
  - Track all actions taken by assistant
  - Searchable: "What did you email to Alice about?"
  - Auditable: "Here's the email I sent on 2026-03-16 at 14:32"
  - Reversible: "Unsend that message" (if platform supports)

**Success Criteria:**
- ✅ Understand 80%+ of delegation requests correctly
- ✅ Show action preview before execution
- ✅ 100% of actions require user approval

### 5.2 Personalization Dashboard

**Problem:** User should see what assistant knows, adjust as needed.

**Deliverables:**
- **ProfileUI** (~500 lines, SwiftUI)
  - Shows: Your profile (as learned by assistant)
    ```
    Jesse Munos

    Style:
    - Communication: Direct, prefers bullet points, signs off with emoji
    - Decision-making: Asks for constraints first, wants tradeoffs

    Preferences:
    - Do not schedule meetings before 10 AM
    - Budget-conscious (prefer low-cost solutions)
    - Interested in: AI, systems design, developer experience

    Projects:
    - Foundation Model Router (active)
    - Project X (completed)
    - Project Y (on hold)

    Key Relationships:
    - Alice (colleague, Project Manager)
    - Bob (friend, CTO)
    ```
  - Edit: update preferences, correct misunderstandings
  - Review: See what was learned and why

- **MemoryBrowser** (enhance existing from Phase 2)
  - View all extracted memories
  - See relationships + connections
  - Edit/delete incorrect ones
  - Example: "I don't prefer bullet points, I prefer detailed narratives" ← correct preference

- **LearningDashboard** (~300 lines)
  - Show learning progress:
    ```
    Feedback processed: 143
    Patterns identified: 8
    Confidence trending: ↑ 8% (better grounding)
    Most common feedback: "Add more context about budget"
    ```
  - Explain what assistant learned recently
  - Adjust learning parameters (e.g., "Learn more aggressively from my feedback")

**Success Criteria:**
- ✅ User can see + edit 100% of learned profile
- ✅ Memory browser helps user understand what's stored
- ✅ Learning dashboard builds user trust + transparency

### 5.3 Conversation Review & Refinement

**Problem:** User should review conversations, refine future behavior.

**Deliverables:**
- **ConversationReview** (~300 lines)
  - After each conversation: Show Q&A
  - Highlight: Sources used, confidence levels, reasoning steps
  - Feedback buttons: "Helpful", "Incomplete", "Wrong", "Great insight"

- **RefinementLoop** (~250 lines)
  - User refines answer: "You missed that we decided to use Rust. Include that next time."
  - Assistant learns + updates memory: "Project preference: Rust (learn from user 2026-03-16)"
  - Future similar questions get better context

**Success Criteria:**
- ✅ Capture feedback from 80%+ of conversations
- ✅ Refinements lead to measurable improvement in next similar query

---

## Phase 6: Production & Deployment (12-16 weeks)

**Goal:** Ship as personal assistant; handle scale, privacy, reliability

### 6.1 Performance Optimization

**Problem:** Current system is local; need sub-100ms responses at scale.

**Deliverables:**
- **IndexOptimization** (~300 lines)
  - Current: BM25 + vector search ≤100ms
  - Target: ≤50ms for 10,000+ memories
  - Techniques: memory pooling, lazy vector indexing, query caching

- **ConcurrencyImprovement** (~250 lines)
  - Parallel memory retrieval: BM25 + vectors in parallel (not sequential)
  - Async I/O: don't block on document reads
  - Result: 50%+ latency reduction

- **InferenceOptimization** (~200 lines)
  - Smaller models for simple questions (Haiku)
  - Larger models only when needed (Sonnet/Opus)
  - Caching responses: "What's my Q2 timeline?" asked 3x = return cached answer

**Success Criteria:**
- ✅ Sub-50ms memory retrieval for 10,000+ items
- ✅ End-to-end response ≤200ms for 95% of queries
- ✅ Model routing reduces costs by 40%+

### 6.2 Privacy & Security

**Problem:** Personal data (emails, documents, decisions) must be protected.

**Deliverables:**
- **PrivacyFramework** (~400 lines)
  - All data encrypted at rest (SQLCipher) + in transit
  - Clear: What data is stored? Where? For how long?
  - User controls: "Delete all memories from 2024" ✓, "Export my data" ✓
  - No sending data to external APIs without explicit opt-in

- **DataMinimization** (~250 lines)
  - Extract only necessary info (not full emails/documents)
  - Anonymize personal data where possible (names → roles)
  - Retention: delete old memories after N days

- **AccessControl** (~200 lines)
  - Device-local by default (all computation on your Mac)
  - Optional cloud: sync memories to encrypted cloud vault (opt-in)
  - API keys stored securely (Keychain)

**Success Criteria:**
- ✅ GDPR/privacy compliant
- ✅ User has full data visibility + control
- ✅ Zero data sent to external APIs without opt-in

### 6.3 Reliability & Fallbacks

**Problem:** System should work even if API is down, network fails, etc.

**Deliverables:**
- **OfflineFirstArchitecture** (~250 lines)
  - All core functionality works offline
  - Cloud integrations (email, chat) queue requests when offline
  - Graceful degradation: "Some recent emails not available (offline)"

- **ErrorRecovery** (~300 lines)
  - API fails? Use local memory only
  - Memory corrupted? Restore from encrypted backup
  - Chat connection lost? Queue message, retry when online
  - User impact: "Offline mode; will sync when connected"

- **HealthMonitoring** (~250 lines)
  - Track: API health, memory integrity, index health
  - Alert user if issues detected
  - Auto-repair: rebuild index if corrupted

**Success Criteria:**
- ✅ Core functionality works 100% offline
- ✅ Automatic recovery from 95%+ of errors
- ✅ <1% data loss even in worst-case scenarios

### 6.4 Distribution & Updates

**Problem:** Users should be able to install + stay updated.

**Deliverables:**
- **AppBundle** (~150 lines)
  - macOS `.app` bundle with installer
  - Launch at startup: stay available 24/7
  - Background mode: answer questions while other apps active

- **UpdateManager** (~200 lines)
  - Check for updates weekly
  - Notify user: "New version available"
  - Install with data migration: preserve memories + settings
  - Rollback if issues detected

- **Analytics** (~150 lines, privacy-preserving)
  - Opt-in anonymized metrics: "How often is feature X used?"
  - No personal data sent
  - Help me understand what's working

**Success Criteria:**
- ✅ Easy install + stay updated
- ✅ <30 min setup time
- ✅ 95%+ uptime

### 6.5 Multi-Device Sync (Optional)

**Problem:** Personal assistant should follow you to iPhone, iPad, etc.

**Deliverables:**
- **CloudSync** (~400 lines)
  - Encrypted cloud vault: memories, preferences, settings
  - Optional iCloud integration
  - Sync on demand + background refresh
  - Conflict resolution: "Updated on Mac + iPhone — merge how?"

- **IOSApp** (~600 lines, SwiftUI)
  - Answer questions on the go
  - Approve actions from phone
  - View memories + conversation history
  - Same privacy guarantees as Mac

**Success Criteria:**
- ✅ Memories sync within 5 minutes across devices
- ✅ No data loss on sync conflicts
- ✅ iOS app feature parity with Mac (core features)

---

## Safety & Guardrails Framework

### Core Principles

**Never Hallucinate:**
- Every factual claim must be grounded in memory/documents
- Confidence scoring prevents overconfidence
- "I don't know" is acceptable answer

**Always Approve:**
- Before taking action (email, calendar, chat) → show preview → require approval
- No silent actions
- Action history visible + auditable

**Learn Carefully:**
- Feedback loop: incorporate user corrections
- Pattern detection: avoid learning bad patterns
- Human-in-the-loop: major preference changes require confirmation

**Maintain Privacy:**
- Local-first: computation on your device
- Encryption everywhere: at rest + in transit
- User control: see + export + delete all data

### Hallucination Detection Checklist

For every response:
- [ ] Is every factual claim sourced? (memory/document/explicit user statement)
- [ ] Confidence level justified? (80% confident = 80% of answer is sourced)
- [ ] Contradicts any documented preferences? (flag if yes)
- [ ] Making predictions without uncertainty? (say "but this is uncertain")
- [ ] Citing sources correctly? (include document + section)

### Action Safety Checklist

Before taking any action:
- [ ] User explicitly delegated this? ("Do this for me")
- [ ] Preview shown + approved by user?
- [ ] Action reversible? (email can unsend, calendar invite can withdraw)
- [ ] Recorded in action history?
- [ ] Follows user's stated preferences? (e.g., don't send email after 6 PM)

---

## Feature Scoping System Integration

The Feature Scoping System becomes critical in Phase 4+:

**How User Drives Agent Evolution:**

1. **User submits request:** "I wish you could sync with my Notion workspace"
2. **Senior PM Agent asks:** What would you use this for? How often? What info matters most?
3. **Senior Dev Agent asks:** How important vs. other features? Do we need real-time sync or daily sync?
4. **User confirms:** "I want daily sync of my current projects + goals"
5. **Scoping system:** APPROVED (fits Phase 5 scope, 15h effort)
6. **Implementation agents spin up:** Build NotionConnector + DailySync feature
7. **Agent deployed automatically** to user's instance
8. **Feedback loop:** User provides feedback, agent learns to better integrate Notion data

**Why This Matters:**
- Agent grows exactly how user needs it
- No feature bloat; only what user requests
- Transparent process: user understands tradeoffs
- Respects historical decisions (e.g., "We use local-first; Notion sync must be encrypted")

---

## Effort Estimates & Timeline

| Phase | Goal | Effort | Timeline |
|-------|------|--------|----------|
| **Phase 2** | ✅ Core Infrastructure | ~10,000 lines | Week 1 ✅ |
| **Phase 3** | Knowledge Graph + Integration | ~3,500 lines | 12-16 weeks |
| **Phase 4** | Learning + Reasoning | ~3,000 lines | 14-18 weeks |
| **Phase 5** | Assistant UI + Dashboard | ~2,500 lines | 10-14 weeks |
| **Phase 6** | Production + Privacy | ~2,000 lines | 12-16 weeks |
| | **Parallel:** Feature Scoping System | ~3,250 lines | 6-8 weeks (own project) |
| **TOTAL** | Personal AI Assistant | ~27,000 lines | ~1 year |

**Critical Path:** Phase 3 → Phase 4 → Phase 5 → Phase 6
(Phase 3 must complete before Phase 4, etc.)

**Parallelizable:** Feature Scoping System can start immediately (own project)

---

## Success Metrics

By end of Phase 6, assistant should:

✅ **Contextual Understanding**
- Can answer 95%+ of your questions using memory + documents
- Confidence calibration: <10% error rate on high-confidence answers
- Never makes up information

✅ **Action Taking**
- Drafts appropriate responses to emails before you send
- Suggests calendar blocking, task creation, meeting scheduling
- 100% of actions previewed + approved before execution

✅ **Learning**
- Improves style/preferences after 20-30 corrections
- Identifies your decision patterns (e.g., "You always ask constraints first")
- Predicts your preferences with >80% accuracy

✅ **Integration**
- Monitors email, chat, documents 24/7
- Answers questions across platforms (Slack, Discord, iMessage)
- Takes action when appropriate (draft responses, suggest meetings)

✅ **Safety**
- Zero hallucinations in production
- All data encrypted at rest + in transit
- User has full visibility + control over memories

✅ **Usability**
- <30 min setup time
- Stays running 24/7 with <1% downtime
- Easy to expand capabilities via feature requests

---

## Next Immediate Steps

1. **Validate Phase 3 Plan** — Review with domain experts, adjust effort estimates
2. **Kick Off Feature Scoping System** — Build as separate project, ready by Phase 3 start
3. **Begin Phase 3 (Week 2)** — Start RelationshipStore + DocumentIndexer in parallel
4. **Monthly Reviews** — Assess progress, adjust roadmap as needed

---

## Product Decisions Finalized ✅

| # | Decision | Your Choice | Impact |
|----|----------|-----------|--------|
| 1 | Computation Model | 100% Local | All processing on your Mac; cloud only for encrypted backups |
| 2 | Chat Platforms (Phase 3) | iMessage + Discord | Highest priority integrations; Slack/Teams deferred |
| 3 | Document Sources | Google Drive + Local Files | Focus on personal docs; Notion deferred to Phase 3.2 |
| 4 | Learning from Feedback | Immediate | Update preferences in real-time (no batch delays) |
| 5 | Cloud Sync | Encrypted Cloud Backups | Optional encrypted sync for multi-device + recovery |

**Rationale:**
- Local-first preserves privacy; cloud is optional backup only
- iMessage + Discord cover personal + community communication
- Google Drive + local files are 80% of personal knowledge
- Immediate learning enables rapid agent improvement
- Encrypted backups provide safety net without forcing cloud

---

**Status:** Long-term vision documented, Phase 3-6 scoped
**Next Gate:** Phase 3 detailed design + kickoff
**Timeline:** ~1 year to full personal assistant
