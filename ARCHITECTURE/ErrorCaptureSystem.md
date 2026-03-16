# Error Capture & Reporting System

**Status:** Architecture Design
**Scope:** Foundation Model Router (Phase 2) + Phase 3+
**Priority:** CRITICAL — Implement in parallel with all workstreams

---

## Vision

Build robust error capture that:
1. **Captures errors** during setup, config, runtime with full context
2. **Logs structured** data (error type, context, stack trace, reproducibility info)
3. **Surfaces to user** with actionable messages + recovery suggestions
4. **Enables reporting** for debugging + feature requests
5. **Tracks resolution** so we know which errors are fixed

---

## Problem Statement

Without error capture:
- Silent failures: user doesn't know why something broke
- Mysterious behavior: "Why isn't Gmail syncing?"
- No debugging info: can't reproduce error locally
- Learning lost: same error recurs because we don't track it
- User friction: frustration without help

---

## Solution: Error Capture Framework

### 1. Error Classification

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

enum ErrorSeverity: Int {
    case info = 0       // Helpful information
    case warning = 1    // Degraded functionality
    case error = 2      // Major failure
    case critical = 3   // System unusable
}
```

### 2. Structured Error Logging

```swift
struct CapturedError {
    let id: UUID                    // Unique error ID for tracking
    let timestamp: Date
    let category: ErrorCategory
    let severity: ErrorSeverity
    let message: String             // User-facing message
    let technicalDetails: String    // Dev-facing stack trace
    let context: ErrorContext       // Where did it happen?
    let reproducible: Bool          // Can user reproduce?
    let suggestions: [String]       // How to fix?
    let affectedComponent: String   // Which module?
    let relatedErrorIds: [UUID]     // Linked errors (same root cause)
}

struct ErrorContext {
    let operation: String           // "DocumentIndexing", "iMessageMonitoring"
    let component: String           // "DocumentIndexer", "iMessageBridge"
    let timestamp: Date
    let systemState: SystemSnapshot // memory, disk, network state
    let userAction: String?         // What was user doing?
    let relatedData: [String: Any]  // Contextual data (document ID, etc.)
}

struct SystemSnapshot {
    let memoryUsedMB: Int
    let diskFreeGB: Int
    let networkConnected: Bool
    let applicationState: String    // foreground/background
    let macOSVersion: String
    let uptime: TimeInterval
}
```

### 3. Error Logger (Actor)

```swift
actor ErrorLogger {
    /// Log an error (called from everywhere)
    func log(
        category: ErrorCategory,
        severity: ErrorSeverity,
        message: String,
        technicalDetails: String? = nil,
        context: ErrorContext,
        suggestions: [String] = [],
        reproducible: Bool = true
    ) async throws -> UUID  // Returns error ID for tracking

    /// Retrieve errors (for UI, debugging)
    func errors(
        category: ErrorCategory? = nil,
        severity: ErrorSeverity? = nil,
        timeframe: TimeInterval? = nil,  // e.g., last 24 hours
        limit: Int = 100
    ) async -> [CapturedError]

    /// Get error by ID
    func error(id: UUID) async -> CapturedError?

    /// Link related errors (same root cause)
    func linkErrors(ids: [UUID]) async throws

    /// Resolve error (mark as fixed)
    func resolveError(
        id: UUID,
        resolution: String,
        buildVersion: String
    ) async throws

    /// Export error log (for debugging)
    func exportLog(
        timeframe: TimeInterval? = nil,
        format: ExportFormat = .json
    ) async throws -> Data

    /// Statistics
    func statistics() async -> ErrorStatistics
}

struct ErrorStatistics {
    let totalErrors: Int
    let byCategory: [String: Int]
    let bySeverity: [String: Int]
    let unresolvedCount: Int
    let lastError: Date?
    let mostCommon: ErrorCategory?
}

enum ExportFormat {
    case json
    case csv
    case markdown
}
```

### 4. User-Facing Error UI

```swift
actor ErrorPresenter {
    /// Show user-friendly error message
    func presentError(
        error: CapturedError,
        in window: NSWindow?
    ) async

    /// Show notification for background errors
    func notifyError(
        error: CapturedError
    ) async

    /// Show error with actionable suggestions
    func presentErrorWithRecovery(
        error: CapturedError,
        actions: [ErrorAction]
    ) async -> ErrorAction?

    /// Dismiss error
    func dismissError(id: UUID) async
}

struct ErrorAction {
    let title: String           // "Retry", "Configure", "View Help"
    let handler: () async throws -> Void
    let isDefault: Bool
}
```

**Error Display:**
```
┌────────────────────────────────────────┐
│ ⚠️ Gmail Sync Failed                    │
├────────────────────────────────────────┤
│                                         │
│ Gmail authentication expired. Your     │
│ refresh token needs updating.          │
│                                         │
│ Error ID: abc-def-123 (for debugging) │
│                                         │
│ [Re-authenticate] [More Info] [Ignore] │
│                                         │
└────────────────────────────────────────┘
```

### 5. Error Reporting

```swift
actor ErrorReporter {
    /// Report error to developer (with user consent)
    func reportError(
        id: UUID,
        attachLogs: Bool = true,
        attachSystemInfo: Bool = true
    ) async throws

    /// Get report status
    func reportStatus(id: UUID) async -> ReportStatus

    enum ReportStatus {
        case notReported
        case reported(timestamp: Date)
        case acknowledged
        case fixed(buildVersion: String)
    }
}
```

### 6. Error Recovery Strategies

```swift
extension ErrorLogger {
    /// Automatic recovery attempt
    func attemptRecovery(errorId: UUID) async -> RecoveryResult

    /// Fallback behavior when error occurs
    func activateFallback(
        component: String,
        mode: FallbackMode
    ) async

    enum FallbackMode {
        case offlineMode          // Use cached data
        case degradedMode         // Reduce features
        case readonly             // Read but don't modify
        case disabled             // Turn off feature
    }
}
```

---

## Error Handling Patterns

### Pattern 1: Async/Await with Error Chaining

```swift
do {
    try await googleDriveConnector.authenticate()
} catch let error as GoogleDriveError {
    let capturedError = CapturedError(
        category: .authenticationFailed,
        severity: .error,
        message: "Failed to authenticate with Google Drive",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(
            operation: "GoogleDriveAuthentication",
            component: "GoogleDriveConnector",
            ...
        ),
        suggestions: [
            "Check your internet connection",
            "Re-authenticate in Settings > Google Drive",
            "Try again in a few minutes"
        ]
    )
    let errorId = try await errorLogger.log(...)
    await errorPresenter.presentError(capturedError)
}
```

### Pattern 2: Background Error Handling

```swift
Task {
    do {
        try await documentIndexer.indexBatch(files)
    } catch {
        let errorId = try await errorLogger.log(
            category: .indexingFailed,
            severity: .warning,  // Not critical
            message: "Some documents failed to index",
            ...
        )
        // Notify silently (don't block user)
        await errorPresenter.notifyError(...)
    }
}
```

### Pattern 3: Recoverable Errors

```swift
do {
    try await emailConnector.sync()
} catch EmailError.rateLimitExceeded {
    let wait = error.retryAfterSeconds
    let recovered = try? await retryWithBackoff(
        delay: wait,
        maxAttempts: 3
    ) { try await emailConnector.sync() }

    if recovered == nil {
        // After max retries, log
        let errorId = try await errorLogger.log(...)
        await errorPresenter.presentError(...)
    }
}
```

---

## Storage & Persistence

**Error Log Location:**
```
~/Library/Application Support/FoundationModelRouter/
├── errors.db           # Encrypted SQLite
├── error_logs/         # JSON exports
└── error_reports/      # Sent reports
```

**Retention Policy:**
- Keep 1000 most recent errors in database
- Export older errors to JSON archives (weekly)
- Auto-cleanup: delete >90 days old (configurable)
- Keep resolved errors for pattern analysis

---

## Debugging Dashboard

**New UI: Settings > Developer > Error Log**

```
┌──────────────────────────────────────┐
│ Error Log & Debugging Dashboard       │
├──────────────────────────────────────┤
│                                       │
│ Filters:                             │
│  Category: [All ▼]                   │
│  Severity: [All ▼]                   │
│  Last 24h / 7 days / All             │
│                                       │
│ Results (14 errors):                 │
│ ──────────────────────────────────   │
│ 🔴 2026-03-16 14:32  Gmail sync fail │
│    Error ID: abc123                  │
│    [View] [Report] [Resolve]         │
│                                       │
│ 🟡 2026-03-16 12:15  Indexing slow   │
│    Error ID: def456                  │
│    [View] [Report]                   │
│                                       │
│ Statistics:                          │
│  Total: 347 errors                   │
│  Resolved: 310 (89%)                 │
│  Unresolved: 37                      │
│  Most common: indexing (42%)         │
│                                       │
│ [Export Log] [Clear All] [Report All]│
│                                       │
└──────────────────────────────────────┘
```

---

## Error Tracking Across Versions

Track which errors were fixed in which builds:

```swift
struct ErrorResolution {
    let errorId: UUID
    let category: ErrorCategory
    let firstOccurrence: Date
    let lastOccurrence: Date
    let occurrenceCount: Int
    let resolvedInBuild: String?  // e.g., "2.1.0"
    let resolution: String
}
```

---

## Integration Points

### Phase 2 (Foundation Model Router)
- Add ErrorLogger to AppDelegate
- Wrap all async operations with error capture
- Add Settings > Error Log UI

### Phase 3 (Knowledge Graph)
- Every workstream calls errorLogger
- Document parsing errors captured
- Network errors tracked
- OAuth failures logged

### Phase 4+ (Future)
- Learning system tracks which errors fixed what
- Auto-suggest fixes based on error history
- Predict errors before they happen

---

## Privacy & Security

✅ **Local Storage Only**
- Errors stored in encrypted database (SQLCipher)
- Stack traces never leave device
- Error reports only on user consent

✅ **PII Handling**
- Strip personal info from errors before reporting
- User can review report before sending
- No auto-sending of error reports

✅ **User Control**
- Settings > Error Reporting (enable/disable)
- View all errors, delete specific ones
- Clear all error history

---

## Success Criteria

✅ **Coverage:** All major code paths have error handling
✅ **User Experience:** Error messages are actionable, not scary
✅ **Developer Experience:** Error dashboard helps debug issues
✅ **Reporting:** Easy to report errors, we get useful context
✅ **Resolution:** Track error resolution across builds

---

## Implementation Timeline

**Phase 2 (Parallel):**
- ErrorLogger actor + storage
- Integrate with AppDelegate
- Basic error UI

**Phase 3 (Parallel with workstreams):**
- Error handling in all WS modules
- ErrorPresenter + debugging dashboard
- Error statistics

**Phase 4+:**
- Error pattern analysis
- Auto-recovery mechanisms
- Predictive error detection

---

## Next Steps

1. ✅ Design approved (this doc)
2. ⏳ Implement ErrorLogger in Phase 2 main project
3. ⏳ Integrate with Phase 3 workstreams
4. ⏳ Build debugging dashboard UI
5. ⏳ Deploy error reporting

---

**Status:** Design complete, ready for implementation
**Scope:** Cross-cutting concern (all phases)
**Owner:** Should be implemented in parallel with Phase 3 workstreams
