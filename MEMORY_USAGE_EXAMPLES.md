# Memory System Usage Examples

## Quick Start

### 1. Initialize Memory System

```swift
import Memory
import Models
import Providers

// Create memory store (lazy initialization - DB opens on first use)
let store = try MemoryStore()

// Create vector index
let vectorIndex = VectorIndexManager(store: store)

// Create extractor with provider factory (optional for Tier 1 extraction)
let config = ModelConfiguration()
let factory = ProviderFactory(configuration: config)
let extractor = MemoryExtractor(providerFactory: factory, store: store)

// Create context injector
let injector = ContextInjectorImpl(vectorIndex: vectorIndex, providerFactory: factory)
```

### 2. Extract Memories from Conversation

```swift
// After receiving assistant response
let turn = (role: "assistant", content: "The project deadline is Friday, March 15. We decided to use Swift for better performance.")

// Extract memories
let memories = try await extractor.extract(from: turn)

// Store extracted memories
for memory in memories {
    try await store.insert(memory)
    try await vectorIndex.add(memory: memory)
}

print("Extracted \(memories.count) memories")
// Output:
// - fact: "The project deadline is Friday, March 15"
// - decision_context: "Decided to use Swift for better performance"
```

### 3. Retrieve Context for Query

```swift
// Before routing query to model
let query = "What's the project deadline?"
let tier = ModelTier.tier3

// Retrieve relevant memories (≤50ms timeout)
let context = try await injector.retrieveContext(
    for: query,
    tier: tier,
    timeout: 0.05
)

print("Retrieved \(context.memoriesUsed.count) memories in \(context.retrievalTimeMs)ms")
print("Token budget: \(context.tokensBudgeted), used: \(context.tokensUsed)")

// Inject into system prompt
let systemPrompt = "You are a helpful assistant."
let augmentedPrompt = injector.injectIntoSystemPrompt(
    systemPrompt,
    memories: context.augmentedSystemPrompt,
    tier: tier
)
```

### 4. Search Memories

```swift
// Hybrid BM25 + vector search
let results = try await vectorIndex.search(
    query: "project deadline",
    topK: 10,
    timeout: 0.1
)

for result in results {
    print("\(result.memory.category): \(result.memory.content)")
    print("  Score: \(result.score) (BM25: \(result.bm25Score), Vector: \(result.vectorScore))")
}
```

### 5. History Compression on Tier Downgrade

```swift
// User switches from Tier 3 → Tier 2 mid-conversation
let sessionTurns: [SessionTurn] = [
    // ... previous conversation turns
]

let compressed = try await injector.compressHistoryOnTierDowngrade(
    oldTier: .tier3,
    newTier: .tier2,
    sessionTurns: sessionTurns
)

print("Compressed \(sessionTurns.count - compressed.recentTurns.count) turns")
print("Compression ratio: \(compressed.compressionRatio)x")
print("Summary: \(compressed.summary)")
print("Recent turns preserved: \(compressed.recentTurns.count)")
```

---

## SwiftUI Memory Browser Integration

```swift
import SwiftUI
import Memory

struct SettingsView: View {
    let store: MemoryStore
    let vectorIndex: VectorIndexManager

    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            // Other settings tabs...

            // Memory tab
            MemoryBrowser(
                viewModel: MemoryBrowserViewModel(
                    store: store,
                    vectorIndex: vectorIndex
                )
            )
            .tabItem {
                Label("Memory", systemImage: "brain")
            }
            .tag(3)
        }
    }
}
```

---

## Advanced Usage

### Manual Memory Creation

```swift
let memory = Memory(
    category: .fact,
    content: "User prefers concise code over verbose",
    confidence: 0.9,
    relevance: 0.7,
    source: "user"
)

try await store.insert(memory)
try await vectorIndex.add(memory: memory)
```

### Query by Category

```swift
let decisions = try await store.queryByCategory(.decisionContext)
print("Found \(decisions.count) decisions")

for decision in decisions {
    print("- \(decision.content) (confidence: \(decision.confidence))")
}
```

### Export Memories

```swift
let viewModel = MemoryBrowserViewModel(store: store, vectorIndex: vectorIndex)

if let fileURL = await viewModel.export() {
    print("Memories exported to: \(fileURL.path)")
    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
}
```

### Prune Old Memories

```swift
// Delete memories older than 90 days
try await store.deleteOlderThan(days: 90)

// Or via UI
await viewModel.prune(olderThanDays: 90)
```

---

## Error Handling

```swift
do {
    let context = try await injector.retrieveContext(
        for: query,
        tier: .tier3
    )
    // Use context
} catch VectorIndexError.timeout {
    // Timeout - use empty context (graceful degradation)
    print("Memory retrieval timed out, proceeding without context")
} catch {
    print("Memory retrieval failed: \(error)")
}
```

---

## Performance Monitoring

```swift
let start = Date()
let results = try await vectorIndex.search(query: "test", topK: 10)
let elapsed = Date().timeIntervalSince(start) * 1000

print("Search took \(elapsed)ms (target: <100ms)")
print("Results: \(results.count)")
```

---

## Database Location & Backup

### Database Path
```swift
// Default location:
// ~/Library/Application Support/FoundationModelRouter/memories.db

// Password stored in Keychain:
// Key: "FoundationModelRouter.MemoryDBPassword"
```

### Manual Backup
```bash
# Copy database file
cp ~/Library/Application\ Support/FoundationModelRouter/memories.db ~/Desktop/backup.db

# Export as JSON via UI
# Settings → Memory → Export
```

### Password Recovery
```swift
// If Keychain password lost, restore from backup
let backupPassword = "..." // From backup file
try Keychain.store(
    key: "FoundationModelRouter.MemoryDBPassword",
    value: backupPassword
)
```

---

## Testing Utilities

```swift
import XCTest
@testable import Memory

class MemoryTests: XCTestCase {
    var store: MemoryStore!

    override func setUp() async throws {
        // Use in-memory database for tests
        store = try MemoryStore()
    }

    func testMemoryInsertion() async throws {
        let memory = Memory(
            category: .fact,
            content: "Test fact",
            confidence: 0.9,
            relevance: 0.8,
            source: "test"
        )

        try await store.insert(memory)

        let retrieved = try await store.get(id: memory.id)
        XCTAssertEqual(retrieved?.content, "Test fact")
    }
}
```

---

## Integration with Router

```swift
import Router
import Memory

class QueryHandler {
    let store: MemoryStore
    let vectorIndex: VectorIndexManager
    let injector: ContextInjectorImpl
    let router: ModelRouter

    func handleQuery(_ query: String) async throws {
        // 1. Retrieve relevant context
        let context = try await injector.retrieveContext(
            for: query,
            tier: .tier3,
            timeout: 0.05
        )

        // 2. Augment system prompt
        let systemPrompt = injector.injectIntoSystemPrompt(
            "You are a helpful assistant.",
            memories: context.augmentedSystemPrompt,
            tier: .tier3
        )

        // 3. Route to provider
        let messages = [Message(role: .user, content: query)]
        let stream = try await router.sendQuery(
            messages: messages,
            systemPrompt: systemPrompt,
            tier: .tier3
        )

        // 4. Process response
        var response = ""
        for try await chunk in stream {
            if case .token(let text) = chunk {
                response += text
            }
        }

        // 5. Extract memories from response
        let memories = try await extractor.extract(
            from: (role: "assistant", content: response)
        )

        for memory in memories {
            try await store.insert(memory)
            try await vectorIndex.add(memory: memory)
        }
    }
}
```

---

## Tier-Specific Context Formatting Examples

### Tier 1 (200 tokens, high-confidence only)
```
Recent facts: Project deadline is Friday; Using Swift for performance; Alice works with design team
```

### Tier 2 (500 tokens, bullet-list)
```
• [fact] Project deadline is Friday, March 15
• [decision_context] Decided to use Swift for better performance
• [relationship_network] Alice works with the design team
```

### Tier 3 (1000 tokens, structured)
```
[fact] Project deadline is Friday, March 15
  Confidence: 90.0%, Relevance: 80.0%

[decision_context] Decided to use Swift for better performance
  Confidence: 90.0%, Relevance: 90.0%
```

### Tier 4 (2000 tokens, full graph)
```
{
  id: abc123,
  category: fact,
  content: "Project deadline is Friday, March 15",
  confidence: 0.9,
  relevance: 0.8,
  source: assistant
}
```

---

## Troubleshooting

### Database won't open
```swift
// Check if password is in Keychain
if Keychain.exists(key: "FoundationModelRouter.MemoryDBPassword") {
    print("Password found in Keychain")
} else {
    print("Password missing - will generate new one")
}
```

### Vector search not working
```swift
// Check macOS version
if #available(macOS 15, *) {
    print("NLEmbedding available")
} else {
    print("NLEmbedding unavailable - using BM25 only")
}

// Check if index is built
let results = try await vectorIndex.search(query: "test", topK: 1)
if results.isEmpty {
    print("Index may need rebuild")
    try await vectorIndex.rebuild(from: try await store.all())
}
```

### Performance issues
```swift
// Check memory count
let count = try await store.count()
print("Total memories: \(count)")

if count > 10000 {
    print("Consider pruning old memories")
    try await store.deleteOlderThan(days: 30)
}
```

---

## Best Practices

1. **Lazy Initialization:** Database opens on first access, not at app launch
2. **Background Extraction:** Extract memories asynchronously after response
3. **Timeout Handling:** Always provide timeout for retrieval (default: 50ms)
4. **Graceful Degradation:** Handle timeout/error by proceeding without context
5. **Regular Pruning:** Delete old memories (90+ days) to maintain performance
6. **Index Rebuild:** Rebuild vector index if search results degrade
7. **Export Backups:** Periodically export memories as JSON for safety

---

For more details, see:
- `WORKSTREAM_2_COMPLETE.md` — Implementation documentation
- `PHASE_2_REQUIREMENTS_FINAL.md` — Specification
- Source files in `Sources/Memory/`
