# Error Handling System: Complete Overview

**Status:** ✅ **DEPLOYED TO BOTH REPOSITORIES**
**Date:** 2026-03-16
**Scope:** Foundation Model Router (Phase 2) + Phase 3 Knowledge Graph

---

## Architecture

All systems share a unified error capture architecture:

### Core Components (Both Projects)

1. **ErrorLogger (actor)**
   - Structured logging with context
   - Stored in encrypted GRDB database
   - Queries by category, severity, date range
   - Error statistics + analytics

2. **CapturedError (struct)**
   - Unique error ID for tracking
   - Category + Severity classification
   - User-facing message + technical details
   - Context snapshot (system state, operation, user action)
   - Recovery suggestions
   - Reproducibility flag

3. **ErrorPresenter (actor)**
   - User-friendly notifications
   - Actionable recovery options
   - Error dashboard (Settings > Developer > Error Log)
   - Error reporting consent flow

4. **Fallback Manager**
   - Graceful degradation modes
   - Offline mode, readonly mode, disabled features
   - Prevents cascade failures

---

## Repository Status

### Phase 2: Foundation Model Router
**Location:** `/Users/jemunos/Documents/foundation model router/`

**Error Handling Files:**
- `ARCHITECTURE/ErrorCaptureSystem.md` — System architecture
- `ARCHITECTURE/Phase2_ErrorHandling_Implementation.md` — Phase 2 integration guide

**Coverage:**
- ✅ WS1 (Overlay UI): Window creation, settings, streaming errors
- ✅ WS2 (Memory): Database, indexing, retrieval errors
- ✅ WS3 (Email): OAuth, sync, extraction errors
- ✅ WS4 (Session): Connectivity, queueing, persistence errors
- ✅ WS5 (Testing): Test failures, performance regressions

**Implementation Ready:** YES
- ErrorLogger actor: ready to implement
- Error presenter UI: ready to implement
- Integration points: defined for all modules
- Test scenarios: documented

**Latest Commit:** `9c42a37`

---

### Phase 3: Knowledge Graph & Integration
**Location:** `/Users/jemunos/Documents/phase-3-knowledge-graph/`

**Error Handling Files:**
- `ARCHITECTURE/ErrorCaptureSystem.md` — System architecture (shared)
- `ARCHITECTURE/Phase3_ErrorHandling_Implementation.md` — Phase 3 integration guide

**Coverage:**
- ✅ WS1 (Relationship Network): Entity ops, inference, query errors
- ✅ WS2 (Document Integration): Google Drive, parsing, search errors
- ✅ WS3 (iMessage): Monitoring, sending, parsing errors
- ✅ WS4 (Discord): Connection, commands, sending errors
- ✅ WS5 (Summarization): Timeout, extraction, storage errors
- ✅ WS6 (Testing): Test execution, coverage, performance

**Implementation Ready:** YES
- Reuses ErrorLogger from Phase 2
- Phase 3-specific error categories defined
- Cascading error patterns documented
- Cross-workstream integration planned

**Latest Commit:** `cee7c37`

---

## Error Handling Across the System

```
┌────────────────────────────────────────────────────────────┐
│         Foundation Model Router (Phase 2)                  │
│  ┌──────────────────────────────────────────────────────┐ │
│  │ WS1, WS2, WS3, WS4, WS5                              │ │
│  │ All emit structured errors to ErrorLogger            │ │
│  └──────────────────────────────────────────────────────┘ │
│                        ▲                                    │
│                        │ (shares ErrorLogger)              │
│                        │                                    │
│  ┌────────────────────────────────────────────────────────┐
│  │           ErrorLogger (Shared Actor)                  │ │
│  ├────────────────────────────────────────────────────────┤ │
│  │  • Captures errors with full context                 │ │
│  │  • Stores in encrypted GRDB database                 │ │
│  │  • Provides queries + statistics                     │ │
│  │  • Enables error reporting + tracking                │ │
│  └────────────────────────────────────────────────────────┘ │
│                        ▲                                    │
│                        │ (shares ErrorLogger)              │
│                        │                                    │
│  ┌──────────────────────────────────────────────────────┐  │
│  │      Phase 3: Knowledge Graph & Integration         │  │
│  │  ┌────────────────────────────────────────────────┐ │  │
│  │  │ WS1, WS2, WS3, WS4, WS5, WS6                  │ │  │
│  │  │ All emit errors to shared ErrorLogger          │ │  │
│  │  └────────────────────────────────────────────────┘ │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                              │
│              ErrorPresenter (Shared UI)                    │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ Settings > Developer > Error Log                     │  │
│  │ Shows errors from BOTH Phase 2 + Phase 3             │  │
│  │ Combined statistics + filtering                      │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                              │
└────────────────────────────────────────────────────────────┘
```

---

## Error Reporting Flow

```
Error Occurs
    ↓
ErrorLogger.log() captured with context
    ↓
ErrorPresenter shows user-friendly message
    ↓
Suggestions offered (retry, settings, help)
    ↓
User approves reporting?
    ├─ YES → ErrorReporter sends to developers
    │         (stack trace + context, no PII)
    │
    └─ NO → Error stored locally for history

Error Dashboard (Settings > Developer)
    ├─ Browse all errors
    ├─ View context + suggestions
    ├─ Link related errors
    ├─ Track resolution status
    └─ Export logs for debugging
```

---

## Consistent Error Categories

Both Phase 2 and Phase 3 use the same error categories:

```swift
enum ErrorCategory: String {
    // Setup / Configuration
    case authenticationFailed = "auth"
    case configurationInvalid = "config"
    case permissionDenied = "permission"

    // Network / Integration
    case networkUnreachable = "network"
    case apiError = "api"
    case oauthExpired = "oauth"

    // Data Storage
    case databaseCorrupted = "database"
    case diskSpaceInsufficient = "disk"
    case encryptionError = "encryption"

    // Processing
    case documentParsingFailed = "parsing"
    case indexingFailed = "indexing"
    case processingTimeout = "timeout"

    // System
    case macOSVersionUnsupported = "macos"
    case frameworkUnavailable = "framework"
    case resourcesExhausted = "resources"

    // Unknown
    case unknown = "unknown"
}
```

---

## Implementation Timeline

### Phase 2 (Parallel with WS1-5)
- **Week 1:** ErrorLogger actor + basic storage
- **Week 2:** ErrorPresenter UI, integrate with AppDelegate
- **Week 3-4:** Add error handling to all modules
- **Week 5:** Dashboard, testing, documentation

### Phase 3 (Parallel with WS1-6)
- **Week 1:** Reuse Phase 2 ErrorLogger
- **Week 2-3:** Error handling in all WS modules
- **Week 4-5:** Dashboard updates, Phase 3 error categories
- **Week 5:** Performance monitoring, cross-project validation

### Combined Testing
- Unit tests for error capture
- Integration tests for error scenarios
- E2E tests for error reporting flow
- Stress tests (many errors, disk full, memory pressure)

---

## Success Criteria

✅ **Phase 2 Errors**
- All modules emit structured errors
- User can see all errors in dashboard
- Error reporting works end-to-end
- <5% silent failures

✅ **Phase 3 Errors**
- Knowledge Graph errors integrated
- Chat integration errors captured
- Document parsing errors logged
- Cross-project error correlation works

✅ **System Health**
- Error statistics reveal patterns
- Most common errors identified
- Trend analysis (improving/degrading?)
- Auto-suggest fixes based on history

---

## File Locations

**Phase 2 (Foundation Model Router):**
```
foundation model router/
├── ARCHITECTURE/
│   ├── ErrorCaptureSystem.md
│   └── Phase2_ErrorHandling_Implementation.md
└── Sources/ (implementation in progress)
```

**Phase 3 (Knowledge Graph):**
```
phase-3-knowledge-graph/
├── ARCHITECTURE/
│   ├── ErrorCaptureSystem.md
│   ├── Phase3_ErrorHandling_Implementation.md
└── Sources/ (implementation in progress)
```

**Shared Documentation:**
- ErrorCaptureSystem.md (same in both repos)
- ERROR_HANDLING_SYSTEM_OVERVIEW.md (this file, in both repos)

---

## Privacy & User Control

✅ **What We Log**
- Error type + category
- Where it happened (operation, component)
- System state (memory, disk, network)
- Stack trace (for debugging)
- User action (what were they doing?)

❌ **What We DON'T Log**
- Email contents
- Document contents
- Chat messages
- Personal information
- API keys or tokens

✅ **User Control**
- View all errors anytime
- Delete specific errors
- Clear entire error log
- Approve/deny error reporting
- Configure retention policy

---

## Next Steps

1. **Immediate:** Begin Phase 2 ErrorLogger implementation
2. **Week 1:** Integrate ErrorPresenter UI
3. **Parallel:** Add error handling to all Phase 2 modules
4. **Week 2:** Begin Phase 3 integration (reuse Phase 2 logger)
5. **Ongoing:** Build dashboard, enable reporting, monitor health

---

## Questions & Issues

For questions about error handling:
- See `ARCHITECTURE/ErrorCaptureSystem.md` for architecture
- See Phase 2 `ARCHITECTURE/Phase2_ErrorHandling_Implementation.md` for P2 details
- See Phase 3 `ARCHITECTURE/Phase3_ErrorHandling_Implementation.md` for P3 details

---

**Status:** Ready for implementation
**Both Projects Aligned:** ✅ YES
**Shared Components:** ✅ ErrorLogger, ErrorPresenter, CapturedError
**Project-Specific:** WS module error handling per project

---

*Generated: 2026-03-16*
*Error Handling System: Foundation Model Router + Phase 3*
*Unified architecture across all systems*
