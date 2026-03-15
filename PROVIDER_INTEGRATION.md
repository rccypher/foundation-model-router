# Provider Integration Layer

This document describes the provider integration layer for the Foundation Model Router, which abstracts multiple AI model providers (Anthropic, Apple Foundation Models, OpenAI) behind a unified interface.

## Architecture Overview

The provider layer consists of:

1. **ModelProvider Protocol** - Unified interface for all providers
2. **ProviderFactory** - Creates and manages provider instances
3. **APIClient** - High-level client with fallback and streaming support
4. **ModelConfiguration** - Secure credential storage and configuration management
5. **Provider Implementations** - Concrete providers for each backend

## Directory Structure

```
Sources/
├── Providers/
│   ├── ProviderFactory.swift          # Factory and protocol definitions
│   ├── AnthropicProvider.swift        # Anthropic API implementation (Tiers 2-4)
│   ├── FoundationModelsProvider.swift # Apple on-device models (Tier 1)
│   └── OpenAIProvider.swift           # OpenAI scaffold (future)
├── Models/
│   ├── ModelConfiguration.swift       # Secure credential storage
│   └── TokenCounter.swift             # Context window management
├── API/
│   └── APIClient.swift                # Unified client interface
└── Overlay/
    └── ResponseStreamer.swift         # UI integration layer

Tests/
└── ProvidersTests/
    ├── MockProvider.swift             # Test doubles
    ├── ProviderFactoryTests.swift     # Factory tests
    ├── APIClientTests.swift           # Client and streaming tests
    ├── ModelConfigurationTests.swift  # Configuration tests
    └── TokenCounterTests.swift        # Token counting tests
```

## Core Components

### 1. ModelProvider Protocol

The `ModelProvider` protocol defines the interface all providers must implement:

```swift
public protocol ModelProvider: Sendable {
    var tier: ModelTier { get }
    var modelIdentifier: String { get }

    func checkAvailability() async throws -> Bool
    func sendQuery(
        messages: [Message],
        systemPrompt: String?,
        maxTokens: Int,
        temperature: Double
    ) async throws -> AsyncThrowingStream<ResponseChunk, Error>
    func cancelRequests() async
}
```

**Key Features:**
- Fully async/await compatible
- Streaming responses via `AsyncThrowingStream` (FR-008)
- Cancellation support (FR-009)
- Sendable-compliant for thread safety

### 2. Tier System

The four-tier model hierarchy from REQUIREMENTS.md:

| Tier | Model | Provider | Role |
|------|-------|----------|------|
| Tier 1 | Apple on-device | FoundationModels | Fast, private, free |
| Tier 2 | claude-haiku-4-5-20251001 | Anthropic | Low-cost cloud |
| Tier 3 | claude-sonnet-4-6 | Anthropic | Mid-capability cloud |
| Tier 4 | claude-opus-4-6 | Anthropic | High-capability cloud |

### 3. Message Format

Standard message format compatible with all providers:

```swift
public struct Message: Codable, Sendable {
    public let role: Role  // .user, .assistant, .system
    public let content: String
    public let timestamp: Date
}
```

### 4. Response Streaming

Responses are streamed via `ResponseChunk` enum:

```swift
public enum ResponseChunk: Sendable {
    case token(String)              // Individual token
    case metadata(ResponseMetadata) // Usage info, finish reason
    case error(Error)              // Error during streaming
    case done                      // Stream complete
}
```

## Provider Implementations

### AnthropicProvider (Tiers 2-4)

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Providers/AnthropicProvider.swift`

**Features:**
- Full SSE (Server-Sent Events) streaming support
- Exponential backoff retry logic (up to 3 attempts)
- Proper error handling for 4xx/5xx responses
- Request cancellation support
- API version: 2023-06-01

**Authentication:**
- API key via `x-api-key` header
- Stored securely in macOS Keychain

**Usage Example:**
```swift
let provider = AnthropicProvider(
    tier: .tier3,
    model: "claude-sonnet-4-6",
    apiKey: apiKey
)

let stream = try await provider.sendQuery(
    messages: messages,
    systemPrompt: "You are a helpful assistant.",
    maxTokens: 4096,
    temperature: 0.7
)

for try await chunk in stream {
    switch chunk {
    case .token(let text):
        print(text, terminator: "")
    case .metadata(let meta):
        print("\nTokens: \(meta.outputTokens ?? 0)")
    case .done:
        break
    }
}
```

### FoundationModelsProvider (Tier 1)

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Providers/FoundationModelsProvider.swift`

**Features:**
- Graceful degradation when unavailable (FR-010)
- Runtime availability checking (macOS 15.0+, Apple Silicon)
- Support for structured output via `@Generable` macro (future)
- No network required - fully on-device

**Availability Requirements:**
- macOS 15.0+ (will be 26 when Framework ships)
- Apple Silicon (M1 or later)
- `FoundationModels` framework available

**Graceful Degradation:**
```swift
if FoundationModelsUtils.isAvailable() {
    // Use Tier 1
} else {
    // Fall back to Tier 2 (Haiku)
    print(FoundationModelsUtils.availabilityMessage())
}
```

**Note:** This is currently a scaffold implementation. The actual Apple FoundationModels API will be different when macOS 26 ships.

### OpenAIProvider (Future)

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Providers/OpenAIProvider.swift`

Currently a minimal scaffold. When implemented, will follow the AnthropicProvider pattern:
- Chat Completions API with streaming
- Bearer token authentication
- SSE format: `data: {json}\n\n`
- Similar retry and error handling

## Configuration & Credentials

### ModelConfiguration

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Models/ModelConfiguration.swift`

Manages all provider configuration with secure Keychain storage:

```swift
let config = ModelConfiguration()

// Store credentials securely
try await config.setAnthropicAPIKey("sk-ant-...")
try await config.setOpenAIAPIKey("sk-...")

// Retrieve credentials
let apiKey = try await config.getAnthropicAPIKey()

// Configure tiers
await config.enableTier(.tier2)
await config.disableTier(.tier1)

// Set defaults
await config.setDefaultTemperature(0.7)
await config.setDefaultMaxTokens(4096)
await config.setMaxFallbackAttempts(2)

// Validate configuration
try await config.validateConfiguration()
```

**Security:**
- API keys stored in macOS Keychain
- Accessible only when unlocked (`kSecAttrAccessibleWhenUnlocked`)
- Automatic encryption by the system
- Keys never exposed in logs or crashes

## API Client

### APIClient

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/API/APIClient.swift`

High-level client that handles provider selection, fallback, and streaming:

```swift
let client = APIClient(configuration: config)

// Send a query with automatic fallback (FR-011)
let (stream, actualTier) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,
    systemPrompt: "You are helpful.",
    maxTokens: 4096,
    temperature: 0.7,
    allowFallback: true
)

print("Using \(actualTier.description)")

// Stream the response
for try await chunk in stream {
    // Handle chunks
}

// Or collect the full response
let (fullText, metadata) = try await APIClient.collectResponse(from: stream)
```

**Key Features:**
- Automatic fallback to higher tiers on failure (FR-011)
- Provider caching for performance
- Request cancellation support (FR-009)
- Tier availability checking
- Streaming and collection utilities

### Fallback Logic (FR-011)

When a tier fails, the client automatically attempts the next higher tier:

1. Tier 1 fails → Try Tier 2 (Haiku)
2. Tier 2 fails → Try Tier 3 (Sonnet)
3. Tier 3 fails → Try Tier 4 (Opus)
4. Tier 4 fails → Throw error

Configurable via `maxFallbackAttempts` in `ModelConfiguration`.

## Token Counting & Context Management

### TokenCounter

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Models/TokenCounter.swift`

Utilities for managing context windows and token limits:

```swift
// Check context limits
let limit = TokenCounter.contextLimit(for: .tier1) // 8,192

// Estimate tokens
let tokens = TokenCounter.estimateTokens(for: messages)

// Check if messages fit
let fits = TokenCounter.fitsInContext(
    messages: messages,
    tier: .tier2,
    maxOutputTokens: 4096
)

// Truncate to fit
let truncated = TokenCounter.truncateToFit(
    messages: longMessages,
    tier: .tier1,
    preserveRecent: 3  // Always keep last 3 messages
)

// Decide whether to compress (FR-025)
if TokenCounter.shouldCompress(messages: messages, tier: tier) {
    // Trigger compression via Tier 1
}
```

**Context Limits:**
- Tier 1: 8,192 tokens (on-device)
- Tiers 2-4: 200,000 tokens (Claude)

**Token Estimation:**
Uses conservative heuristics (~4 chars per token) to avoid context overflow. Actual tokenization depends on the model.

## UI Integration

### ResponseStreamer

**Location:** `/Users/jemunos/Documents/foundation model router/Sources/Overlay/ResponseStreamer.swift`

SwiftUI-compatible observable object for streaming to UI:

```swift
@StateObject private var streamer = ResponseStreamer()

// Stream a response
let (stream, tier) = try await apiClient.sendQuery(...)
streamer.streamResponse(stream, tier: tier)

// In SwiftUI view
Text(streamer.displayText)
Text(streamer.statusMessage)
if let tokens = streamer.tokenCountDisplay {
    Text(tokens)
}

// Cancel if needed
streamer.cancel()
```

**Published Properties:**
- `displayText` - Accumulated response text
- `isStreaming` - Whether currently streaming
- `metadata` - Response metadata (token counts, etc.)
- `error` - Any error that occurred
- `actualTier` - Which tier was used

## Error Handling

### ProviderError

```swift
public enum ProviderError: Error, LocalizedError {
    case providerUnavailable(tier: ModelTier)
    case missingCredentials(provider: String)
    case networkError(underlying: Error)
    case apiError(statusCode: Int, message: String)
    case invalidResponse
    case requestCancelled
    case contextWindowExceeded(maxTokens: Int, actualTokens: Int)
}
```

### ConfigurationError

```swift
public enum ConfigurationError: Error, LocalizedError {
    case missingCredentials(provider: String, message: String)
    case keychainError(message: String)
    case invalidConfiguration(message: String)
}
```

## Testing

Comprehensive test suite in `/Users/jemunos/Documents/foundation model router/Tests/ProvidersTests/`:

### MockProvider

Test double for provider testing:

```swift
let mock = MockProvider(tier: .tier2)
mock.mockResponse = "Test response"
mock.shouldFail = false

let stream = try await mock.sendQuery(...)
// Verify behavior
```

### Test Coverage

1. **ProviderFactoryTests** - Provider creation, caching, fallback logic
2. **APIClientTests** - Streaming, cancellation, tier availability
3. **ModelConfigurationTests** - Credential storage, tier management, validation
4. **TokenCounterTests** - Token estimation, truncation, context management

Run tests:
```bash
swift test
```

## Integration with Router

The provider layer integrates with the routing system (to be implemented):

```swift
// In ModelRouter.swift (future)
let client = APIClient(configuration: config)
let tier = determineOptimalTier(for: query)

let (stream, actualTier) = try await client.sendQuery(
    messages: conversationHistory,
    tier: tier,
    allowFallback: true
)

// Send to UI
responseStreamer.streamResponse(stream, tier: actualTier)
```

## Requirements Mapping

| Requirement | Implementation | Location |
|-------------|----------------|----------|
| FR-008 (Streaming) | `AsyncThrowingStream<ResponseChunk>` | ProviderFactory.swift |
| FR-009 (Cancellation) | `cancelRequests()` protocol method | All providers |
| FR-010 (Graceful degradation) | `FoundationModelsUtils.isAvailable()` | FoundationModelsProvider.swift |
| FR-011 (Tier fallback) | `fallbackTier()` in factory | APIClient.swift |
| Tier 1-4 mapping | `ProviderFactory.provider(for:)` | ProviderFactory.swift |
| Secure credentials | Keychain storage | ModelConfiguration.swift |
| Context management | Token counting utilities | TokenCounter.swift |

## Future Work

1. **Complete FoundationModels Integration**
   - Implement actual `@Generable` macro usage when macOS 26 ships
   - Add structured output for memory extraction
   - Optimize warm-up and model loading

2. **Implement OpenAI Provider**
   - Chat Completions API
   - Streaming support
   - Error handling and retry logic

3. **Enhanced Token Counting**
   - Use actual tokenizer libraries (tiktoken, etc.)
   - Per-model token limits
   - More accurate estimates

4. **Advanced Features**
   - Request queuing for offline mode
   - Response caching
   - Usage tracking and analytics
   - Rate limiting

## Examples

### Complete Usage Example

```swift
import Foundation

// 1. Set up configuration
let config = ModelConfiguration()
try await config.setAnthropicAPIKey("sk-ant-...")
try await config.setDefaultTemperature(0.7)
try await config.validateConfiguration()

// 2. Create client
let client = APIClient(configuration: config)

// 3. Build conversation
let messages = [
    Message(role: .user, content: "What is the capital of France?")
]

// 4. Send query with fallback
let (stream, tier) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,  // Start with Haiku
    systemPrompt: "You are a helpful assistant.",
    maxTokens: 1024,
    temperature: 0.7,
    allowFallback: true
)

print("Using \(tier.description)")

// 5. Stream response
var fullResponse = ""
for try await chunk in stream {
    switch chunk {
    case .token(let text):
        print(text, terminator: "")
        fullResponse += text
    case .metadata(let meta):
        print("\n\nTokens used: \(meta.inputTokens ?? 0) in, \(meta.outputTokens ?? 0) out")
    case .error(let error):
        print("Error: \(error)")
    case .done:
        print("\nDone!")
    }
}

// 6. Continue conversation
let followUp = Message(role: .user, content: "What is its population?")
let updatedMessages = messages + [
    Message(role: .assistant, content: fullResponse),
    followUp
]

// Check if conversation fits in context
if TokenCounter.fitsInContext(messages: updatedMessages, tier: tier) {
    let (stream2, _) = try await client.sendQuery(
        messages: updatedMessages,
        tier: tier
    )
    // Process stream2...
} else {
    print("Context window exceeded, truncating history")
    let truncated = TokenCounter.truncateToFit(
        messages: updatedMessages,
        tier: tier,
        preserveRecent: 3
    )
    // Use truncated messages...
}
```

## Performance Considerations

1. **Provider Caching** - Providers are cached after creation for reuse
2. **Lazy Session Creation** - URLSession created only when needed
3. **Streaming** - Responses streamed to UI without full buffering
4. **Async/Await** - Full concurrency support, no blocking
5. **Actor Isolation** - Thread-safe configuration and client

## Security Considerations

1. **Keychain Storage** - API keys never stored in UserDefaults or files
2. **No Logging** - API keys never logged or printed
3. **TLS** - All API calls use HTTPS
4. **Timeout Protection** - Requests timeout after reasonable intervals
5. **Access Control** - Keychain items only accessible when unlocked

## Summary

The provider integration layer successfully abstracts Anthropic, Apple Foundation Models, and OpenAI behind a unified interface. It provides:

- ✅ Clean abstraction with `ModelProvider` protocol
- ✅ Full Anthropic implementation (Tiers 2-4)
- ✅ Foundation Models scaffold with graceful degradation (Tier 1)
- ✅ OpenAI scaffold for future expansion
- ✅ Secure credential storage via Keychain
- ✅ Streaming support (FR-008)
- ✅ Cancellation support (FR-009)
- ✅ Automatic fallback (FR-011)
- ✅ Token counting and context management
- ✅ Comprehensive test coverage
- ✅ UI integration layer
- ✅ Thread-safe actor-based design

The implementation is pragmatic, focusing on the most critical components (Anthropic provider) while establishing scaffolding for future work (Foundation Models, OpenAI).
