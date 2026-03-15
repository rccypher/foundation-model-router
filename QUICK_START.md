# Provider Integration Layer - Quick Start Guide

Get started with the Foundation Model Router provider layer in 5 minutes.

## Prerequisites

- macOS 14.0+ (macOS 15.0+ for Foundation Models)
- Xcode 15.0+
- Swift 5.9+
- Anthropic API key (for Tiers 2-4)

## Basic Setup

### 1. Configure API Keys

```swift
import Foundation

// Create configuration
let config = ModelConfiguration()

// Set your Anthropic API key (required for Tiers 2-4)
try await config.setAnthropicAPIKey("sk-ant-your-api-key-here")

// Optional: Set OpenAI key (for future use)
try await config.setOpenAIAPIKey("sk-your-openai-key-here")

// Validate configuration
try await config.validateConfiguration()
```

### 2. Create API Client

```swift
// Initialize the client
let client = APIClient(configuration: config)

// Check tier availability
let availability = await client.getAvailableTiers()
print("Available tiers: \(availability)")
```

### 3. Send Your First Query

```swift
// Simple query
let (stream, tier) = try await client.sendSimpleQuery(
    prompt: "What is the capital of France?",
    tier: .tier2  // Start with Haiku (cost-effective)
)

print("Using \(tier.description)")

// Stream the response
for try await chunk in stream {
    switch chunk {
    case .token(let text):
        print(text, terminator: "")  // Print tokens as they arrive
    case .metadata(let meta):
        print("\n\nTokens: \(meta.inputTokens ?? 0) in, \(meta.outputTokens ?? 0) out")
    case .done:
        print("\nComplete!")
    case .error(let error):
        print("\nError: \(error)")
    }
}
```

## Common Usage Patterns

### Pattern 1: Conversational Query

```swift
// Build conversation history
var messages = [
    Message(role: .user, content: "What is machine learning?")
]

// Send initial query
let (stream1, tier1) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,
    systemPrompt: "You are a helpful AI assistant.",
    maxTokens: 1024,
    temperature: 0.7
)

// Collect response
let (response, metadata) = try await APIClient.collectResponse(from: stream1)
print("Assistant: \(response)")

// Continue conversation
messages.append(Message(role: .assistant, content: response))
messages.append(Message(role: .user, content: "Can you give me an example?"))

let (stream2, _) = try await client.sendQuery(
    messages: messages,
    tier: tier1  // Use same tier
)

// Process stream2...
```

### Pattern 2: With Automatic Fallback

```swift
// Try Tier 2 (Haiku), but allow fallback to higher tiers if it fails
let (stream, actualTier) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,
    allowFallback: true  // Will try Tier 3, then 4 if Tier 2 fails
)

if actualTier != .tier2 {
    print("Fell back to \(actualTier.description)")
}
```

### Pattern 3: Context Window Management

```swift
// Check if messages fit in context
let fits = TokenCounter.fitsInContext(
    messages: longConversation,
    tier: .tier2,
    maxOutputTokens: 4096
)

if !fits {
    print("Context window exceeded, truncating...")

    // Truncate to fit, keeping most recent 3 messages
    let truncated = TokenCounter.truncateToFit(
        messages: longConversation,
        tier: .tier2,
        preserveRecent: 3
    )

    // Use truncated messages
    let (stream, _) = try await client.sendQuery(
        messages: truncated,
        tier: .tier2
    )
}
```

### Pattern 4: Request Cancellation

```swift
// Start a long-running query
Task {
    let (stream, _) = try await client.sendQuery(
        messages: messages,
        tier: .tier2
    )

    for try await chunk in stream {
        // Process chunks
    }
}

// Cancel if user navigates away
await client.cancelAllRequests()
```

### Pattern 5: SwiftUI Integration

```swift
import SwiftUI

struct ChatView: View {
    @StateObject private var streamer = ResponseStreamer()
    @State private var input = ""
    @State private var apiClient: APIClient

    var body: some View {
        VStack {
            // Display streaming response
            ScrollView {
                Text(streamer.displayText)
                    .textSelection(.enabled)
                    .padding()
            }

            // Status bar
            HStack {
                Text(streamer.statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                if let tokens = streamer.tokenCountDisplay {
                    Text(tokens)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal)

            // Input field
            HStack {
                TextField("Ask anything...", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        sendQuery()
                    }

                Button("Send") {
                    sendQuery()
                }
                .disabled(input.isEmpty || streamer.isStreaming)

                if streamer.isStreaming {
                    Button("Cancel") {
                        streamer.cancel()
                    }
                }
            }
            .padding()
        }
    }

    private func sendQuery() {
        let query = input
        input = ""

        Task {
            do {
                let (stream, tier) = try await apiClient.sendSimpleQuery(
                    prompt: query,
                    tier: .tier2
                )

                streamer.streamResponse(stream, tier: tier)
            } catch {
                print("Error: \(error)")
            }
        }
    }
}
```

## Configuration Options

### Tier Management

```swift
// Disable expensive tiers
await config.disableTier(.tier4)

// Check if tier is enabled
let enabled = await config.isTierEnabled(.tier2)

// Enable specific tiers only
let restrictedConfig = ModelConfiguration(
    enabledTiers: [.tier2, .tier3]  // Only Haiku and Sonnet
)
```

### Default Parameters

```swift
// Set default temperature (0.0 = deterministic, 1.0 = creative)
await config.setDefaultTemperature(0.7)

// Set default max tokens
await config.setDefaultMaxTokens(4096)

// Set max fallback attempts
await config.setMaxFallbackAttempts(2)
```

## Error Handling

```swift
do {
    let (stream, _) = try await client.sendQuery(...)

    for try await chunk in stream {
        switch chunk {
        case .token(let text):
            print(text, terminator: "")
        case .error(let error):
            // Handle streaming error
            print("Stream error: \(error)")
        case .done:
            break
        }
    }
} catch ProviderError.providerUnavailable(let tier) {
    print("Provider for \(tier) is unavailable")
} catch ProviderError.missingCredentials(let provider) {
    print("Missing API key for \(provider)")
} catch ProviderError.apiError(let code, let message) {
    print("API error (\(code)): \(message)")
} catch ProviderError.networkError(let underlying) {
    print("Network error: \(underlying)")
} catch ProviderError.contextWindowExceeded(let max, let actual) {
    print("Context exceeded: \(actual) > \(max)")
} catch {
    print("Unexpected error: \(error)")
}
```

## Foundation Models (Tier 1)

```swift
// Check if on-device model is available
if FoundationModelsUtils.isAvailable() {
    print("Tier 1 (on-device) is available")

    // Try to use Tier 1
    let (stream, tier) = try await client.sendQuery(
        messages: messages,
        tier: .tier1,
        allowFallback: true  // Falls back to Tier 2 if unavailable
    )
} else {
    print(FoundationModelsUtils.availabilityMessage())
    // "On-device Foundation Model requires macOS 15.0 or later"
    // or "On-device Foundation Model requires Apple Silicon"
}
```

## Best Practices

### 1. Always Use Fallback for User Queries
```swift
// Good: Gracefully falls back if tier unavailable
let (stream, _) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,
    allowFallback: true
)

// Bad: Will fail if Tier 2 is down
let (stream, _) = try await client.sendQuery(
    messages: messages,
    tier: .tier2,
    allowFallback: false
)
```

### 2. Check Context Before Sending
```swift
// Good: Validate context fits
if TokenCounter.fitsInContext(messages: messages, tier: tier) {
    // Send query
} else {
    // Truncate or compress first
}

// Bad: Send without checking, may fail
let (stream, _) = try await client.sendQuery(messages: veryLongHistory, tier: tier)
```

### 3. Handle Cancellation in Long Operations
```swift
// Good: Support cancellation
Task {
    defer {
        // Clean up when cancelled
    }

    let (stream, _) = try await client.sendQuery(...)
    // Process stream
}

// Bad: No cancellation support
let (stream, _) = try await client.sendQuery(...)
```

### 4. Validate Configuration Before Use
```swift
// Good: Validate early
try await config.validateConfiguration()
let client = APIClient(configuration: config)

// Bad: Will fail later when used
let client = APIClient(configuration: config)
// ... fails when trying to send query
```

### 5. Use Appropriate Tiers
```swift
// Good: Match tier to task complexity
let simpleTask = .tier2  // Haiku for simple queries
let complexTask = .tier3  // Sonnet for analysis
let criticalTask = .tier4  // Opus for critical reasoning

// Bad: Always using highest tier
let allTasks = .tier4  // Expensive!
```

## Debugging

### Enable Provider Logging
```swift
// Check tier availability
let availability = await client.getAvailableTiers()
for (tier, isAvailable) in availability.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
    print("\(tier.description): \(isAvailable ? "✓" : "✗")")
}

// Test API key validity
let provider = try await factory.provider(for: .tier2)
let available = try await provider.checkAvailability()
print("Provider available: \(available)")
```

### Track Token Usage
```swift
let (stream, _) = try await client.sendQuery(...)

var totalTokens = 0
for try await chunk in stream {
    switch chunk {
    case .metadata(let meta):
        if let input = meta.inputTokens, let output = meta.outputTokens {
            totalTokens = input + output
            print("Total tokens: \(totalTokens)")
        }
    default:
        break
    }
}
```

### Monitor Context Usage
```swift
let info = ContextWindowInfo.forTier(
    .tier2,
    messages: messages,
    maxOutputTokens: 4096
)

print("Context usage: \(info.usagePercentage)%")
print("Remaining: \(info.remainingTokens) tokens")

if info.isNearCapacity {
    print("Warning: Near context limit")
}
```

## Testing

### Using MockProvider
```swift
import XCTest
@testable import FoundationModelRouter

func testQueryProcessing() async throws {
    // Create mock provider
    let mock = MockProvider(tier: .tier2)
    mock.mockResponse = "Test response from mock"
    mock.simulatedDelay = 0.1

    // Test streaming
    let messages = [Message(role: .user, content: "Test")]
    let stream = try await mock.sendQuery(
        messages: messages,
        systemPrompt: nil,
        maxTokens: 100,
        temperature: 0.7
    )

    // Verify response
    var tokens: [String] = []
    for try await chunk in stream {
        if case .token(let text) = chunk {
            tokens.append(text)
        }
    }

    XCTAssertFalse(tokens.isEmpty)
    XCTAssertTrue(mock.sendQueryCalled)
}
```

## Troubleshooting

### "Missing credentials for Anthropic"
```swift
// Verify API key is set
let apiKey = try await config.getAnthropicAPIKey()
if apiKey == nil {
    try await config.setAnthropicAPIKey("sk-ant-...")
}
```

### "Provider for Tier X is unavailable"
```swift
// Check availability
let available = await client.checkTierAvailability(.tier2)
if !available {
    // Try fallback
    let (stream, actualTier) = try await client.sendQuery(
        messages: messages,
        tier: .tier2,
        allowFallback: true
    )
}
```

### "Context window exceeded"
```swift
// Truncate messages
let truncated = TokenCounter.truncateToFit(
    messages: longHistory,
    tier: .tier2,
    preserveRecent: 3
)

let (stream, _) = try await client.sendQuery(
    messages: truncated,
    tier: .tier2
)
```

## Next Steps

- Read the full [Provider Integration Guide](PROVIDER_INTEGRATION.md)
- Review the [Implementation Summary](IMPLEMENTATION_SUMMARY.md)
- Explore the test files for more examples
- Check the inline documentation in source files

## Support

For issues or questions:
1. Check the comprehensive documentation in `PROVIDER_INTEGRATION.md`
2. Review test files for usage examples
3. Examine inline code documentation
4. Refer to `REQUIREMENTS.md` for system requirements

## License

See project LICENSE file.
