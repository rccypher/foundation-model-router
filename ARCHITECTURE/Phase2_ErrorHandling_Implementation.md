# Phase 2: Error Handling Implementation Guide

**Status:** Implementation Ready
**Scope:** Foundation Model Router Phase 2
**Related:** See `ErrorCaptureSystem.md` for overall architecture

---

## Overview

Integrate the comprehensive error capture system into Phase 2 (completed workstreams). All Phase 2 components should emit structured errors with context, severity, and recovery suggestions.

---

## Phase 2 Error Handling Coverage

### Workstream 1: Overlay UI & Chat Interface

**Error Points:**
- Hotkey activation failure (Cmd+K doesn't work)
- Window initialization timeout
- Session creation/restoration failure
- Message streaming interruption
- Settings panel load/save failure
- Keyboard shortcut conflicts

**Example:**
```swift
// OverlayWindowController.swift
do {
    try window = await createOverlayWindow()
} catch {
    let errorId = try await errorLogger.log(
        category: .frameworkUnavailable,
        severity: .error,
        message: "Failed to create overlay window. The UI overlay may not be available.",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(
            operation: "OverlayWindowInitialization",
            component: "OverlayWindowController",
            systemState: await systemSnapshot(),
            userAction: "Launched application"
        ),
        suggestions: [
            "Ensure you're running macOS 14 or later",
            "Try restarting the application",
            "Check System Preferences > Accessibility for permissions"
        ],
        reproducible: true
    )
    await errorPresenter.presentError(...)
}
```

### Workstream 2: Memory System (Critical Path)

**Error Points:**
- Database corruption / decrypt failure
- MemoryStore initialization timeout
- Vector index rebuild failure
- Memory extraction timeout
- Full-text search errors
- Context injection failures

**Example:**
```swift
// MemoryStore.swift
do {
    try db = try DatabaseQueue(
        path: databasePath,
        configuration: sqlCipherConfig
    )
} catch {
    let errorId = try await errorLogger.log(
        category: .databaseCorrupted,
        severity: .critical,
        message: "Memory database is corrupted or cannot be opened. Your memories cannot be accessed.",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(
            operation: "MemoryStoreInitialization",
            component: "MemoryStore",
            systemState: await systemSnapshot(),
            relatedData: ["databasePath": databasePath]
        ),
        suggestions: [
            "Try restoring from encrypted backup: Settings > Backup & Recovery",
            "If that fails, you may need to reset the memory database",
            "Contact support with Error ID for assistance"
        ],
        reproducible: false  // Hard to reproduce
    )
    await errorPresenter.presentError(...)
    // Activate fallback: offline mode
    await fallbackManager.activateFallback(
        component: "MemoryStore",
        mode: .offlineMode
    )
}
```

### Workstream 3: Email Integration

**Error Points:**
- Gmail OAuth2 failure
- Email fetching timeout
- Classification error
- Memory extraction failure
- Sync scheduling issues
- Token refresh failure

**Example:**
```swift
// GmailAuthenticator.swift
do {
    try await authenticate(clientId: id, secret: secret)
} catch let error as GoogleAuthError {
    let errorId = try await errorLogger.log(
        category: .authenticationFailed,
        severity: .error,
        message: "Gmail authentication failed. Email features are temporarily unavailable.",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(
            operation: "GmailOAuth2",
            component: "GmailAuthenticator"
        ),
        suggestions: [
            "Check your internet connection",
            "Sign out and sign back in: Settings > Email > Disconnect",
            "Try again in a few minutes",
            "Check that your Gmail account has 2FA disabled or using app passwords"
        ],
        reproducible: true
    )
    // Fallback: no email features until authenticated
    await emailManager.activateFallback(mode: .disabled)
}
```

### Workstream 4: Session & Network Management

**Error Points:**
- Session persistence failure
- Connectivity monitoring errors
- Offline queue overflow
- Rate limiting violations
- Network reconnection delay

**Example:**
```swift
// ConnectivityMonitor.swift
do {
    try await monitor.start()
} catch {
    let errorId = try await errorLogger.log(
        category: .networkUnreachable,
        severity: .warning,
        message: "Network monitoring unavailable. The app will still work, but offline detection may not function.",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(
            operation: "ConnectivityMonitoring",
            component: "ConnectivityMonitor"
        ),
        suggestions: [
            "This is usually temporary",
            "The app can still work in offline mode"
        ],
        reproducible: false
    )
    // Fallback: assume online
    await fallbackManager.activateFallback(
        component: "ConnectivityMonitor",
        mode: .readonly
    )
}
```

### Workstream 5: Testing & QA

**Error Points:**
- Test suite failures
- Performance regression detection
- Coverage threshold violations

---

## Implementation Strategy

### Step 1: Add ErrorLogger to AppDelegate

```swift
// AppDelegate.swift
@main
class AppDelegate: NSObject, NSApplicationDelegate {
    var errorLogger: ErrorLogger?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize error logger first (before everything else)
        Task {
            self.errorLogger = try await ErrorLogger(
                databasePath: "~/Library/Application Support/FoundationModelRouter/errors.db"
            )
        }
        // ... rest of initialization
    }
}
```

### Step 2: Wrap All Async Operations

**Pattern:**
```swift
do {
    try await someAsyncOperation()
} catch {
    let errorId = try await errorLogger.log(
        category: .categoryFromError(error),
        severity: .determineSeverity(error),
        message: "User-friendly message",
        technicalDetails: error.localizedDescription,
        context: ErrorContext(...),
        suggestions: ["Action 1", "Action 2"],
        reproducible: canUserReproduce(error)
    )
    // Present to user or handle silently
    await errorPresenter.presentError(...)
}
```

### Step 3: Add Error Settings UI

**Settings > Developer > Error Log**
- Browse errors by category/severity/date
- View error details + stack trace
- Report errors to developers
- Clear error history
- Export error logs

### Step 4: Integrate with Phase 2 Workstreams

Add error handling to each WS:
- ✅ WS1 (Overlay): window creation, settings save/load, streaming
- ✅ WS2 (Memory): database operations, indexing, retrieval
- ✅ WS3 (Email): OAuth, syncing, extraction
- ✅ WS4 (Session): connectivity, queue, persistence
- ✅ WS5 (Testing): test failures, regressions

---

## Critical Error Scenarios

### Scenario 1: Memory Database Corruption

**When:** User launches app, MemoryStore fails to open
**How to Detect:** SQLCipher decryption error, database file corrupted
**Recovery:**
1. Show: "Memory database corrupted"
2. Suggest: "Restore from backup?" → YES
3. If backup: restore and restart
4. If no backup: warn about data loss, reset database
5. Log: CapturedError with full context

### Scenario 2: Gmail Token Expired During Sync

**When:** Scheduled email sync fails
**How to Detect:** OAuth token refresh returns 401
**Recovery:**
1. Log: AuthenticationFailed with moderate severity
2. Show notification: "Gmail auth expired, please reconnect"
3. Don't block user; email features degraded
4. Offer: "Re-authenticate" button in Settings
5. Auto-retry after user re-authenticates

### Scenario 3: Network Offline During Operation

**When:** User performs action while offline
**How to Detect:** Network unreachable error from API call
**Recovery:**
1. Detect offline status (Phase 4 WS4 ConnectivityMonitor)
2. Queue request in OfflineQueueManager
3. Show: "Offline. This will be sent when you're back online."
4. Auto-dispatch when reconnected
5. Track in error log (info level, not error)

### Scenario 4: Disk Space Exhausted

**When:** Vector index rebuild or email sync fills disk
**How to Detect:** Write operation returns "disk full" error
**Recovery:**
1. Log: DiskSpaceInsufficient with critical severity
2. Show: "Storage full. Please free up space."
3. Suggest: Delete old messages, clear caches
4. Offer: "View storage usage" → opens Finder
5. Disable indexing until space available

---

## Monitoring & Analytics

**What We Track:**
- Error frequency by category (is Gmail sync failing more?)
- Error severity distribution (critical vs. warnings)
- Recovery success rate (did user's action fix it?)
- Time to resolution (how long until error fixed?)
- Most common errors (where should we focus?)

**Dashboard Metrics:**
```
┌──────────────────────────────────┐
│ Error Statistics (Phase 2)        │
├──────────────────────────────────┤
│                                   │
│ Total Errors: 342                 │
│ Last 24h: 12                      │
│ Resolved: 310 (91%)               │
│ Unresolved: 32 (9%)               │
│                                   │
│ By Severity:                      │
│  Critical: 2 (Gmail auth)         │
│  Error: 8 (memory issues)         │
│  Warning: 28 (timeouts)           │
│  Info: 304 (recoverable)          │
│                                   │
│ Most Common (Last 7 Days):        │
│  1. Session timeout (14)          │
│  2. Network reconnect delay (8)   │
│  3. Memory indexing slow (5)      │
│  4. Gmail sync intermittent (4)   │
│                                   │
└──────────────────────────────────┘
```

---

## Testing Error Handling

**Unit Tests:**
```swift
func testErrorLogger_LogsCriticalError() async throws {
    let errorId = try await errorLogger.log(
        category: .databaseCorrupted,
        severity: .critical,
        message: "Test error",
        context: TestContext(),
        reproducible: true
    )

    let logged = await errorLogger.error(id: errorId)
    XCTAssertEqual(logged?.severity, .critical)
}

func testErrorPresenter_ShowsUserFriendlyMessage() async throws {
    let error = CapturedError(...)
    await errorPresenter.presentError(error)
    // Verify UI update occurred
}
```

**Integration Tests:**
```swift
func testGmailSync_LogsErrorOnFailure() async throws {
    // Mock Gmail API to return 401
    mockGmailAPI.returnError(.unauthorized)

    // Attempt sync
    try? await emailManager.sync()

    // Verify error was logged
    let errors = await errorLogger.errors(
        category: .authenticationFailed
    )
    XCTAssertGreaterThan(errors.count, 0)
}
```

---

## Success Criteria for Phase 2

✅ **Coverage:** All major operations have error handling
✅ **User Experience:** Error messages are clear + actionable
✅ **Developer Experience:** Error dashboard helps debug
✅ **Logging:** All errors captured with full context
✅ **Recovery:** Fallback modes prevent system crashes
✅ **Testing:** Error scenarios covered in unit + integration tests

---

## Timeline

**Week 1 (Parallel with WS1-5):**
- ErrorLogger actor + storage implementation
- Integrate with AppDelegate
- Basic error presenter UI

**Week 2-3:**
- Add error handling to all WS modules
- Settings > Error Log UI
- Error statistics dashboard

**Week 4:**
- Performance monitoring
- Error reporting system
- Documentation + testing

---

## Related Documents

- `ARCHITECTURE/ErrorCaptureSystem.md` — Overall system design
- Phase 3 Error Handling — Implementation in Knowledge Graph
- Testing Guide — Error scenario test cases

---

**Status:** Ready for implementation
**Priority:** High (foundation for reliability)
**Owner:** Should be implemented in parallel with all workstreams
