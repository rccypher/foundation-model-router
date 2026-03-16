# Testing Guide - Foundation Model Router

## Workstream 5: Testing & Quality Assurance

**Timeline:** 50-60 hours (Week 2-6, throughout implementation)
**Coverage Targets:** >85% Memory System, >70% Critical Paths, >70% Overall

---

## Table of Contents

1. [Test Structure](#test-structure)
2. [Running Tests](#running-tests)
3. [Test Suites](#test-suites)
4. [Shared Test Utilities](#shared-test-utilities)
5. [Coverage Requirements](#coverage-requirements)
6. [Performance Baselines](#performance-baselines)
7. [CI/CD Integration](#cicd-integration)

---

## Test Structure

```
Tests/
├── Shared/                          # Shared test utilities
│   ├── TestMemoryStore.swift        # In-memory test database
│   ├── MockConnectivityMonitor.swift # Network state simulation
│   └── PerformanceTestUtilities.swift # Performance measurement tools
│
├── MemoryTests/                     # Target: >85% coverage
│   ├── MemoryStoreTests.swift       # CRUD, encryption, schema, performance
│   ├── ContextInjectorTests.swift   # Memory context injection
│   ├── MemoryExtractorTests.swift   # Extraction accuracy, deduplication
│   ├── VectorIndexManagerTests.swift # Index rebuild, retrieval, hybrid scoring
│   └── MemoryBrowserTests.swift     # Search, filter, edit, export
│
├── RouterTests/                     # Phase 1 tests (existing)
│   ├── ModelRouterTests.swift
│   └── ComplexityEvaluatorTests.swift
│
├── ProvidersTests/                  # Phase 1 tests (existing)
│   ├── APIClientTests.swift
│   ├── TokenCounterTests.swift
│   ├── MockProvider.swift
│   ├── ModelConfigurationTests.swift
│   └── ProviderFactoryTests.swift
│
├── OverlayTests/                    # Target: >70% coverage
│   ├── ChatOverlayViewTests.swift   # Message rendering, code blocks, links
│   ├── OverlayWindowControllerTests.swift # Hotkey, positioning, dismiss
│   ├── ErrorPresenterTests.swift    # Error display (401, 429, 5xx)
│   └── FooterRendererTests.swift    # Signal labels, token count, compression
│
├── SessionTests/                    # Target: >70% coverage
│   ├── SessionManagerTests.swift    # Timeout, clear, caps, context
│   ├── ConnectivityMonitorTests.swift # State transitions, reachability
│   └── OfflineQueueManagerTests.swift # Queue storage, auto-dispatch, backoff
│
├── EmailTests/                      # Target: >70% coverage
│   ├── EmailClassifierTests.swift   # Classification F1 > 0.75
│   └── GmailSyncManagerTests.swift  # Incremental sync, deduplication
│
├── IntegrationTests/                # Target: >70% critical paths
│   ├── EndToEndQueryFlowTests.swift # Complete query flow
│   ├── TierSwitchTests.swift        # Tier switching, compression
│   ├── OfflineQueueIntegrationTests.swift # Offline → online workflow
│   ├── EmailSyncIntegrationTests.swift # Email sync → memory extraction
│   └── SessionResumeTests.swift     # Cross-session resume
│
└── PerformanceTests/                # Baseline measurements
    └── PerformanceBaselineTests.swift # Overlay <100ms, Memory ≤100ms p95
```

---

## Running Tests

### Quick Start

```bash
# Run all tests
swift test

# Or use the convenience script
./run_tests.sh
```

### Run Specific Test Suites

```bash
# Memory tests only
./run_tests.sh memory

# Integration tests only
./run_tests.sh integration

# Performance tests only (may take longer)
./run_tests.sh performance
```

### Run Individual Test Files

```bash
# Run specific test target
swift test --filter MemoryStoreTests

# Run specific test method
swift test --filter MemoryStoreTests/testQueryPerformance
```

### Generate Coverage Report

```bash
# Run tests with coverage
./run_tests.sh coverage

# Or manually
swift test --enable-code-coverage

# View coverage report
xcrun llvm-cov report \
  .build/debug/FoundationModelRouterPackageTests.xctest/Contents/MacOS/FoundationModelRouterPackageTests \
  -instr-profile=.build/debug/codecov/default.profdata \
  -ignore-filename-regex=".build|Tests" \
  -use-color
```

---

## Test Suites

### 1. Memory Tests (>85% coverage)

**MemoryStoreTests**
- Schema creation and table initialization
- CRUD operations (insert, get, update, delete)
- Query performance (<100ms)
- Index effectiveness
- Data integrity (timestamps, confidence ranges)

**ContextInjectorTests**
- Pre-routing retrieval (async, non-blocking)
- Timeout handling (proceed without context if >50ms)
- Tier-aware formatting (T1: 0 tokens, T2: 500, T3: 2000, T4: 8000)
- History compression (downward tier switch)
- Offline queue context (omit session context)

**MemoryExtractorTests**
- Extraction accuracy per category (fact, decision, relationship, project, preference, constraint)
- Confidence scoring (0-1 range, sensible values)
- Deduplication (similar extractions → update existing)
- Heuristic fallback (keyword-based when AI unavailable)
- Timeout handling (>5s → skip silently)

**VectorIndexManagerTests**
- Index rebuild from 1000 memories (<5s)
- Retrieval accuracy (top-K semantically relevant)
- Hybrid scoring (BM25 + vector, normalized 0-1)
- Timeout fallback (>50ms → partial results)
- Incremental update (<100ms per memory)

### 2. Session Tests (>70% coverage)

**SessionManagerTests**
- Timeout trigger (30min inactivity → clear session)
- Explicit clear (Cmd+K confirmation flow)
- Session caps (500 turns OR 50k tokens)
- Context preservation (across queries)

**ConnectivityMonitorTests**
- State transitions (offline ↔ online)
- Interface detection (WiFi vs cellular)
- Reachability checks
- Flaky connection handling

**OfflineQueueManagerTests**
- Queue storage (≤20 queries in offline_queue table)
- Auto-dispatch on reconnection
- Exponential backoff (1s, 2s, 4s, 8s)
- Rate limiting (max 5 concurrent, 10 req/min)

### 3. Integration Tests (>70% critical paths)

**EndToEndQueryFlowTests**
- Complete flow: input → memory retrieval → routing → dispatch → streaming → extraction → session save
- Error handling (provider errors, network errors)
- Performance (end-to-end latency)

**TierSwitchTests**
- Downward tier switch (T3 → T2) with compression
- Compression triggers when history exceeds new tier limit
- 3 recent turns preserved verbatim
- Compressed history ≤200 tokens for T2
- Footer shows "history compressed for Haiku"

**OfflineQueueIntegrationTests**
- Offline → online workflow
- Queue auto-dispatch
- Response shows "[Sent while offline — no conversation context]"
- Memory injection still applied

### 4. Performance Tests (Baselines)

**PerformanceBaselineTests**
- Overlay response: <100ms (hotkey → visible)
- Memory retrieval: ≤100ms p95, <50ms p50, <200ms p99
- Vector index rebuild: <5s for 1000 memories
- Email sync: <30s for 50 emails (classify + extract)

**Measurement Tools:**
```swift
// Measure async operations
let metrics = try await PerformanceTestUtilities.measure(iterations: 10) {
    let _ = try self.testStore.queryMemories(limit: 10)
}

// Assert performance targets
metrics.assertP95Below(0.100) // 100ms
metrics.assertP99Below(0.200) // 200ms
```

---

## Shared Test Utilities

### TestMemoryStore

In-memory SQLite database for fast, isolated testing. No encryption, automatic cleanup.

```swift
// Initialize
let testStore = try TestMemoryStore()

// Populate with sample data
try testStore.populateWithSampleData()

// CRUD operations
try testStore.insertMemory(id: "mem_001", category: "fact", ...)
let memory = try testStore.getMemory(id: "mem_001")
try testStore.updateMemory(id: "mem_001", confidence: 0.9)
try testStore.deleteMemory(id: "mem_001")

// Query
let memories = try testStore.queryMemories(category: "fact", limit: 10)

// Cleanup
try testStore.clearAllData()
```

### MockConnectivityMonitor

Simulates network state transitions for testing offline scenarios.

```swift
// Initialize
let mockMonitor = MockConnectivityMonitor(initialState: .online)

// Simulate state changes
mockMonitor.simulateOffline()
mockMonitor.simulateOnline()
mockMonitor.simulateCellular()

// Simulate flaky connection
await mockMonitor.simulateFlaky(transitions: 5, interval: 0.1)

// Check state
let reachable = await mockMonitor.checkReachability()
```

### PerformanceTestUtilities

Performance measurement and reporting tools.

```swift
// Measure operation
let metrics = try await PerformanceTestUtilities.measure(
    iterations: 10,
    warmup: 2
) {
    try await someAsyncOperation()
}

// View metrics
print(metrics) // Shows min, max, mean, median, p50, p95, p99

// Assert performance targets
metrics.assertAllBelow(0.100)  // All iterations <100ms
metrics.assertP95Below(0.100)  // P95 <100ms
metrics.assertP99Below(0.200)  // P99 <200ms
```

---

## Coverage Requirements

### Overall Targets

- **Memory System:** >85% coverage
- **Critical Paths:** >70% coverage
- **Overall Goal:** >70% coverage

### Priority Areas

**High Priority (>85% coverage):**
- MemoryStore (CRUD, schema, performance)
- VectorIndexManager (indexing, retrieval)
- MemoryExtractor (extraction accuracy)
- ContextInjector (injection logic)

**Medium Priority (>70% coverage):**
- SessionManager (lifecycle, caps)
- ConnectivityMonitor (state transitions)
- OfflineQueueManager (queueing, dispatch)
- EmailClassifier (F1 > 0.75)
- Integration tests (critical flows)

**Lower Priority (best effort):**
- UI components (overlay, settings)
- Error presentation
- Footer rendering

---

## Performance Baselines

**Target Platform:** M1 MacBook Air, release build, warm start

| Operation | Target | Measurement |
|-----------|--------|-------------|
| Overlay hotkey response | <100ms | All iterations |
| Memory retrieval | ≤100ms | P95 |
| Memory retrieval | <50ms | P50 |
| Memory retrieval | <200ms | P99 |
| Vector index rebuild | <5s | 1000 memories |
| Email sync throughput | <30s | 50 emails (classify + extract) |
| Query by category | <100ms | With indexes |

---

## CI/CD Integration

### GitHub Actions (Template)

```yaml
name: Tests

on: [push, pull_request]

jobs:
  test:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Build
        run: swift build
      - name: Run tests
        run: swift test --enable-code-coverage
      - name: Generate coverage
        run: |
          xcrun llvm-cov export \
            .build/debug/FoundationModelRouterPackageTests.xctest/Contents/MacOS/FoundationModelRouterPackageTests \
            -instr-profile=.build/debug/codecov/default.profdata \
            -format=lcov > coverage.lcov
      - name: Upload coverage
        uses: codecov/codecov-action@v3
        with:
          files: ./coverage.lcov
```

---

## Test Development Guidelines

### Writing Tests

1. **Use descriptive names:** `testQueryPerformance()` not `test1()`
2. **Follow AAA pattern:** Arrange, Act, Assert
3. **Test one thing:** Each test method tests one behavior
4. **Use fixtures:** Leverage `MemoryTestFixtures.sampleMemories()`
5. **Clean up:** Use `setUp()` and `tearDown()` properly
6. **Async tests:** Use `async throws` for async operations

### Example Test

```swift
func testMemoryRetrievalLatency() async throws {
    // Arrange: Set up test data
    try testStore.populateWithSampleData()

    // Act: Perform operation
    let start = CFAbsoluteTimeGetCurrent()
    let memories = try testStore.queryMemories(limit: 10)
    let end = CFAbsoluteTimeGetCurrent()

    // Assert: Verify results
    let elapsed = (end - start) * 1000 // ms
    XCTAssertLessThan(elapsed, 100, "Query should complete in <100ms")
    XCTAssertGreaterThan(memories.count, 0)
}
```

### Mocking vs Real Components

**Use mocks for:**
- External dependencies (APIs, network)
- Slow operations (API calls, large computations)
- Error scenarios (timeouts, failures)

**Use real components for:**
- Internal logic (routing, extraction)
- Database operations (with in-memory DB)
- Performance tests (to get accurate measurements)

---

## Troubleshooting

### Tests fail to build

```bash
# Clean build artifacts
swift package clean

# Resolve dependencies
swift package resolve

# Rebuild
swift build
```

### Tests hang or timeout

- Check for missing `await` on async calls
- Verify mock responses are configured
- Look for infinite loops in test logic

### Performance tests fail

- Ensure release build: `swift test -c release`
- Close background apps
- Run on target hardware (M1 MacBook Air for baselines)
- Increase timeout if on slower hardware

### Coverage not generated

```bash
# Ensure code coverage is enabled
swift test --enable-code-coverage

# Check that .profdata file exists
ls -la .build/debug/codecov/
```

---

## Success Criteria

- ✅ Unit test suite: >85% Memory System coverage
- ✅ Integration tests: all critical flows passing
- ✅ UI tests: overlay, settings, errors all interactive
- ✅ Performance: <100ms overlay, ≤100ms memory retrieval
- ✅ Overall: >70% critical path coverage
- ✅ Build: `swift test` passes without failures or warnings
- ✅ CI: Tests run on every commit (if CI configured)

---

## Timeline & Execution

**Week 2:** Unit tests (mock Phase 1, prepare infrastructure) ✅
**Week 3:** Integration tests (as WS1-4 deliver components)
**Week 4:** UI tests (as Overlay/Settings ready)
**Week 5:** Performance tests (baseline measurements)
**Week 6:** Final coverage sweep, bug fixes

---

## Resources

- [XCTest Documentation](https://developer.apple.com/documentation/xctest)
- [Swift Testing Best Practices](https://www.swiftbysundell.com/articles/testing-swift-code/)
- [GRDB Testing Guide](https://github.com/groue/GRDB.swift#testing)
- [Code Coverage in Swift](https://www.swift.org/blog/code-coverage/)

---

**Workstream 5 Lead:** Testing & Quality Assurance Team
**Last Updated:** March 15, 2026
**Status:** Infrastructure Complete, Ready for Component Testing
