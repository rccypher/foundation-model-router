# Workstream 4 Integration Guide

This guide shows how to integrate Workstream 4 (Session & Network Management) with other workstreams.

---

## Quick Start

### 1. Import Modules

```swift
import Session
import NetworkMonitoring
```

### 2. Initialize Components

```swift
// In AppDelegate.applicationDidFinishLaunching()
Task {
    // Start connectivity monitoring
    try await ConnectivityMonitor.shared.start()

    // Register network callback
    await ConnectivityMonitor.shared.onOnlineStatusChanged { isOnline in
        if isOnline {
            Task {
                try? await OfflineQueueManager.shared.dispatchPending()
            }
        }
    }

    // Check for pending offline queries
    if await ConnectivityMonitor.shared.isOnline {
        try await OfflineQueueManager.shared.dispatchPending()
    }
}
```

---

## Integration Points

### A. Overlay UI (Workstream 1) → SessionStore

**In ChatOverlayView.swift:**

```swift
import Session

@StateObject private var sessionStore = SessionStore(timeoutMinutes: 30)

// On message send
func sendMessage(_ text: String) async {
    // Add user message
    await sessionStore.appendUser(content: text)

    // Check capacity before routing
    let (exceeded, reason) = await sessionStore.checkCapacity()
    if exceeded {
        // Show capacity banner
        showCapacityWarning(reason!)
        return
    }

    // Route and send via APIClient
    let response = try await APIClient.sendMessage(text)

    // Add assistant message
    await sessionStore.appendAssistant(
        content: response.content,
        model: response.model,
        tokenCount: response.tokens
    )
}

// On window hide
func onWindowHidden() {
    Task {
        await sessionStore.setWindowHidden(true)
    }
}

// On window show
func onWindowShown() {
    Task {
        await sessionStore.setWindowHidden(false)

        // Check if timed out
        if await sessionStore.checkTimeout() {
            // Show resume dialog or clear
            showSessionTimeoutDialog()
        }
    }
}

// On clear session (Cmd+K)
func clearSession() async throws {
    try await sessionStore.clear()
}
```

**In SessionManager.swift (existing):**

```swift
import Session

// Replace UserDefaults persistence with SessionStore
private let sessionStore = SessionStore(timeoutMinutes: 30)

func addUserMessage(_ content: String) async {
    await sessionStore.appendUser(content: content)
    // Update UI...
}

func onWindowHidden() async {
    await sessionStore.setWindowHidden(true)

    // Start timeout check
    if await sessionStore.checkTimeout() {
        try? await handleTimeout()
    }
}

private func handleTimeout() async throws {
    // Clear and persist
    try await sessionStore.clear()

    // Update UI
    isTimedOut = true
}
```

---

### B. MemoryStore (Workstream 2) → SessionStore

**In SessionStore.swift (update placeholder):**

```swift
import Memory

private func persistToMemoryStore(endedReason: String) async throws {
    guard !messages.isEmpty else { return }

    let summary = generateSessionSummary()

    // Save session record
    try await MemoryStore.shared.saveSession(
        id: sessionID,
        createdAt: createdAt,
        endedAt: Date(),
        endedReason: endedReason,
        turnCount: getTurnCount(),
        tokenCount: getTokenCount(),
        summary: summary
    )

    // Save each turn
    for (index, message) in messages.enumerated() {
        try await MemoryStore.shared.saveSessionTurn(
            sessionID: sessionID,
            turnIndex: index,
            role: message.role,
            content: message.content,
            timestamp: Date()
        )
    }
}
```

**In MemoryStore.swift (add methods):**

```swift
/// Save a session to the database
func saveSession(
    id: UUID,
    createdAt: Date,
    endedAt: Date,
    endedReason: String,
    turnCount: Int,
    tokenCount: Int,
    summary: String
) async throws {
    try await db.write { db in
        try db.execute(
            sql: """
                INSERT INTO sessions (id, created_at, ended_at, ended_reason, turn_count, token_count, summary)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [id.uuidString, createdAt.timeIntervalSince1970, endedAt.timeIntervalSince1970,
                       endedReason, turnCount, tokenCount, summary]
        )
    }
}

/// Save a session turn
func saveSessionTurn(
    sessionID: UUID,
    turnIndex: Int,
    role: MessageRole,
    content: String,
    timestamp: Date
) async throws {
    try await db.write { db in
        try db.execute(
            sql: """
                INSERT INTO session_turns (id, session_id, turn_index, role, content, timestamp)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
            arguments: [UUID().uuidString, sessionID.uuidString, turnIndex,
                       role.rawValue, content, timestamp.timeIntervalSince1970]
        )
    }
}
```

---

### C. OfflineQueueManager → MemoryStore

**In OfflineQueueManager.swift (update placeholders):**

```swift
import Memory

private func loadQueueFromStorage() async {
    do {
        let rows = try await MemoryStore.shared.db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, query_text, tier_override, created_at, retry_count, dispatch_error
                FROM offline_queue
                WHERE dispatched_at IS NULL
                ORDER BY created_at
                """)
        }

        queue = rows.map { row in
            OfflineQuery(
                id: UUID(uuidString: row["id"])!,
                queryText: row["query_text"],
                tierOverride: row["tier_override"].map { ModelTier(rawValue: $0) } ?? nil,
                createdAt: Date(timeIntervalSince1970: row["created_at"]),
                retryCount: row["retry_count"] ?? 0,
                dispatchError: row["dispatch_error"]
            )
        }
    } catch {
        // Log error, start with empty queue
        queue = []
    }
}

private func saveQueueToStorage() async throws {
    try await MemoryStore.shared.db.write { db in
        // Clear existing
        try db.execute(sql: "DELETE FROM offline_queue")

        // Insert current queue
        for query in queue {
            try db.execute(
                sql: """
                    INSERT INTO offline_queue (id, query_text, tier_override, created_at,
                                              dispatched_at, dispatch_error, retry_count)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [query.id.uuidString, query.queryText, query.tierOverride?.rawValue,
                           query.createdAt.timeIntervalSince1970, query.dispatchedAt?.timeIntervalSince1970,
                           query.dispatchError, query.retryCount]
            )
        }
    }
}
```

---

### D. OfflineQueueManager → APIClient (Phase 1)

**In OfflineQueueManager.swift (update dispatchQuery):**

```swift
import API

private func dispatchQuery(_ query: OfflineQuery) async throws {
    var currentQuery = query

    for attempt in 0..<Self.maxRetries {
        do {
            // Call APIClient
            let response = try await APIClient.shared.sendMessage(
                query.queryText,
                tier: query.tierOverride,
                offline: true // Flag to disable memory injection
            )

            // Success: mark as dispatched
            currentQuery.dispatchedAt = Date()
            currentQuery.dispatchResponseID = response.id
            updateQueryInQueue(currentQuery)
            try await saveQueueToStorage()
            return

        } catch {
            // Apply exponential backoff
            currentQuery.retryCount += 1
            currentQuery.dispatchError = error.localizedDescription
            updateQueryInQueue(currentQuery)

            if attempt < Self.maxRetries - 1 {
                let backoffDelay = exponentialBackoff(attempt: attempt)
                try await Task.sleep(nanoseconds: UInt64(backoffDelay * 1_000_000_000))
            } else {
                // Max retries exceeded
                currentQuery.dispatchError = "Max retries exceeded: \(error.localizedDescription)"
                updateQueryInQueue(currentQuery)
                try await saveQueueToStorage()
                throw OfflineQueueError.dispatchFailed(error)
            }
        }
    }
}
```

---

### E. AppDelegate Integration

**In AppDelegate.swift (complete implementations):**

```swift
import Session
import NetworkMonitoring
import Memory
import Overlay

func applicationDidFinishLaunching(_ notification: Notification) {
    // Step 1: Restore window position
    if let frameString = UserDefaults.standard.string(forKey: windowFrameKey),
       let frame = NSRectFromString(frameString) {
        OverlayWindowController.shared.window?.setFrame(frame, display: true)
    }

    // Step 2: Initialize MemoryStore
    Task {
        _ = try? await MemoryStore.shared
    }

    // Step 3: Initialize ConnectivityMonitor
    Task {
        try? await ConnectivityMonitor.shared.start()

        // Register callback
        await ConnectivityMonitor.shared.onOnlineStatusChanged { isOnline in
            if isOnline {
                Task {
                    try? await OfflineQueueManager.shared.dispatchPending()
                }
            }
        }
    }

    // Step 4: Pre-warm overlay
    Task {
        _ = OverlayWindowController.shared
    }

    // Step 5: Dispatch pending queries
    Task {
        if await ConnectivityMonitor.shared.isOnline {
            try? await OfflineQueueManager.shared.dispatchPending()
        }
    }
}

func applicationWillResignActive(_ notification: Notification) {
    // Save window position
    if let frame = OverlayWindowController.shared.window?.frame {
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: windowFrameKey)
    }

    // Save session
    Task {
        try? await SessionStore.shared.clear()
    }
}

func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Task {
        // Save window position
        if let frame = OverlayWindowController.shared.window?.frame {
            UserDefaults.standard.set(NSStringFromRect(frame), forKey: windowFrameKey)
        }

        // Save session
        try? await SessionStore.shared.clear()

        // Compact MemoryStore
        try? await MemoryStore.shared.compact()

        // Synchronize UserDefaults
        UserDefaults.standard.synchronize()

        // Reply terminate now
        sender.reply(toApplicationShouldTerminate: true)
    }

    return .terminateLater
}
```

---

## Settings UI Integration

### Session Settings (Settings → Session)

```swift
import Session

struct SessionSettingsView: View {
    @State private var timeoutMinutes: Int = 30

    var body: some View {
        Form {
            Section("Session Timeout") {
                Picker("Timeout after window hidden", selection: $timeoutMinutes) {
                    Text("5 minutes").tag(5)
                    Text("15 minutes").tag(15)
                    Text("30 minutes").tag(30)
                    Text("60 minutes").tag(60)
                    Text("Never").tag(0)
                }
                .onChange(of: timeoutMinutes) { newValue in
                    SessionStore.shared.timeoutMinutes = newValue
                }

                Text("Session will clear after \(timeoutMinutes) minutes of window inactivity")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Session Limits") {
                Text("Max turns: \(SessionStore.maxTurns)")
                Text("Max tokens: \(SessionStore.maxTokens)")
            }
        }
    }
}
```

### Offline Queue (Settings → Memory → Offline Queue)

```swift
import NetworkMonitoring

struct OfflineQueueView: View {
    @State private var queries: [OfflineQuery] = []

    var body: some View {
        List {
            ForEach(queries) { query in
                VStack(alignment: .leading) {
                    Text(query.queryText)
                        .lineLimit(2)

                    HStack {
                        if let error = query.dispatchError {
                            Text("Error: \(error)")
                                .font(.caption)
                                .foregroundColor(.red)
                        }

                        Spacer()

                        Text("\(query.retryCount) retries")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        deleteQuery(query.id)
                    }

                    if query.dispatchError != nil {
                        Button("Retry") {
                            retryQuery(query.id)
                        }
                    }
                }
            }
        }
        .onAppear {
            loadQueries()
        }
    }

    private func loadQueries() {
        Task {
            queries = await OfflineQueueManager.shared.getAll()
        }
    }

    private func deleteQuery(_ id: UUID) {
        Task {
            try? await OfflineQueueManager.shared.deleteQueued(queryID: id)
            loadQueries()
        }
    }

    private func retryQuery(_ id: UUID) {
        Task {
            try? await OfflineQueueManager.shared.retryFailed(queryID: id)
            loadQueries()
        }
    }
}
```

---

## Offline Mode UI

### Overlay Banner (when offline)

```swift
import NetworkMonitoring

struct OfflineBanner: View {
    @State private var isOnline = true

    var body: some View {
        Group {
            if !isOnline {
                HStack {
                    Image(systemName: "wifi.slash")
                    Text("No internet connection")
                    Spacer()
                    Button("Queue Query") {
                        queueCurrentQuery()
                    }
                }
                .padding()
                .background(Color.red.opacity(0.1))
            }
        }
        .onAppear {
            startMonitoring()
        }
    }

    private func startMonitoring() {
        Task {
            isOnline = await ConnectivityMonitor.shared.isOnline

            await ConnectivityMonitor.shared.onOnlineStatusChanged { online in
                DispatchQueue.main.async {
                    isOnline = online
                }
            }
        }
    }

    private func queueCurrentQuery() {
        // Queue query for later dispatch
        Task {
            try? await OfflineQueueManager.shared.enqueue(
                query: currentQueryText,
                tier: selectedTier
            )
        }
    }
}
```

---

## Complete Flow Example

### User sends message while offline:

```swift
func sendMessage(_ text: String) async {
    // 1. Check connectivity
    let isOnline = await ConnectivityMonitor.shared.isOnline

    if !isOnline {
        // 2. Show offline banner with options
        showOfflineBanner()

        // User chooses "Queue for later"
        try? await OfflineQueueManager.shared.enqueue(
            query: text,
            tier: currentTier
        )

        showToast("Query queued. Will send when online.")
        return
    }

    // 3. Add to session
    await sessionStore.appendUser(content: text)

    // 4. Check capacity
    let (exceeded, reason) = await sessionStore.checkCapacity()
    if exceeded {
        showCapacityWarning(reason!)
        return
    }

    // 5. Send via APIClient
    let response = try await APIClient.sendMessage(text, tier: currentTier)

    // 6. Add response to session
    await sessionStore.appendAssistant(
        content: response.content,
        model: response.model,
        tokenCount: response.tokens
    )
}

// When connectivity restored:
Task {
    await ConnectivityMonitor.shared.onOnlineStatusChanged { isOnline in
        if isOnline {
            Task {
                // Auto-dispatch queued queries
                try? await OfflineQueueManager.shared.dispatchPending()

                showToast("Sending \(count) queued queries...")
            }
        }
    }
}
```

---

## Testing Integration

### Integration Test Example

```swift
import XCTest
@testable import Session
@testable import NetworkMonitoring
@testable import Memory

class SessionNetworkIntegrationTests: XCTestCase {
    func testOfflineQueuePersistence() async throws {
        // Queue queries
        try await OfflineQueueManager.shared.enqueue(query: "Test 1", tier: .tier2)
        try await OfflineQueueManager.shared.enqueue(query: "Test 2", tier: .tier3)

        // Verify persistence
        let queries = await OfflineQueueManager.shared.getAll()
        XCTAssertEqual(queries.count, 2)

        // Simulate app restart (reload from MemoryStore)
        await OfflineQueueManager.shared.loadQueueFromStorage()

        let reloadedQueries = await OfflineQueueManager.shared.getAll()
        XCTAssertEqual(reloadedQueries.count, 2)
    }

    func testSessionPersistenceOnTimeout() async throws {
        // Create session
        let store = SessionStore(timeoutMinutes: 1)
        await store.appendUser(content: "Test query")

        // Trigger timeout
        await store.setWindowHidden(true)
        // Wait for timeout (in real scenario)

        // Clear and persist
        try await store.clear()

        // Verify saved to MemoryStore
        let savedSessions = try await MemoryStore.shared.getSessions()
        XCTAssertGreaterThan(savedSessions.count, 0)
    }
}
```

---

## Troubleshooting

### Issue: Session not persisting

**Check:**
1. Is MemoryStore initialized? `await MemoryStore.shared`
2. Is `clear()` being called? Check AppDelegate termination
3. Check database schema: `sessions` and `session_turns` tables exist

### Issue: Offline queue not dispatching

**Check:**
1. Is ConnectivityMonitor started? `try await ConnectivityMonitor.shared.start()`
2. Is callback registered? Check `onOnlineStatusChanged`
3. Check queue count: `await OfflineQueueManager.shared.count()`
4. Check for errors: `await OfflineQueueManager.shared.getAll()` → check `dispatchError`

### Issue: Session timeout not working

**Check:**
1. Is window hidden event firing? `await sessionStore.setWindowHidden(true)`
2. Is timeout disabled? Check `timeoutMinutes` (0 = never)
3. Is `checkTimeout()` being called periodically?

---

## Performance Considerations

### 1. Session Persistence

- Persist only on timeout, clear, or app termination (not every message)
- Use background queue for MemoryStore writes
- Limit session summary length to 200 chars

### 2. Offline Queue Dispatch

- Max 5 concurrent requests (prevents API rate limits)
- Exponential backoff prevents rapid retries
- Batch processing reduces context switches

### 3. Connectivity Monitoring

- NWPathMonitor runs on dedicated `.utility` queue
- Callbacks dispatched to main thread only on state change
- Reachability checks cached (avoid excessive pings)

---

## Summary

Workstream 4 integrates seamlessly with:

- **WS1 (Overlay):** Session management, window visibility
- **WS2 (Memory):** Session persistence, offline queue storage
- **Phase 1 (API):** Offline query dispatch

All integration points are clearly marked and ready for implementation.
