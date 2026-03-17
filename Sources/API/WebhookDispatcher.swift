import Foundation

/// Manages webhook subscriptions and event dispatching
public actor WebhookDispatcher {
    private var subscriptions: [String: Set<WebhookSubscription>] = [:]
    private var eventQueue: [WebhookEvent] = []
    private let lock = NSLock()
    private var dispatchTask: Task<Void, Never>?

    public init() {
        startDispatchLoop()
    }

    deinit {
        dispatchTask?.cancel()
    }

    // MARK: - Webhook Management

    /// Subscribe to webhook events
    public func subscribe(
        endpoint: URL,
        eventTypes: [String],
        id: String = UUID().uuidString
    ) -> String {
        lock.lock()
        defer { lock.unlock() }

        let subscription = WebhookSubscription(
            id: id,
            endpoint: endpoint,
            eventTypes: Set(eventTypes),
            createdAt: Date()
        )

        for eventType in eventTypes {
            if subscriptions[eventType] == nil {
                subscriptions[eventType] = []
            }
            subscriptions[eventType]?.insert(subscription)
        }

        return id
    }

    /// Unsubscribe from webhook events
    public func unsubscribe(id: String) {
        lock.lock()
        defer { lock.unlock() }

        for eventType in subscriptions.keys {
            subscriptions[eventType]?.removeAll { $0.id == id }
        }
    }

    /// Dispatch an event to subscribed webhooks
    public func dispatch(event: WebhookEvent) async {
        lock.lock()
        let relevantSubscriptions = subscriptions[event.type] ?? []
        lock.unlock()

        for subscription in relevantSubscriptions {
            Task {
                await sendWebhook(event: event, to: subscription)
            }
        }
    }

    /// Get active subscriptions
    public func getSubscriptions() -> [WebhookSubscription] {
        lock.lock()
        defer { lock.unlock() }

        var unique = Set<WebhookSubscription>()
        for subscriptions in subscriptions.values {
            unique.formUnion(subscriptions)
        }
        return Array(unique)
    }

    /// Get subscriptions for event type
    public func getSubscriptions(for eventType: String) -> [WebhookSubscription] {
        lock.lock()
        defer { lock.unlock() }

        return Array(subscriptions[eventType] ?? [])
    }

    // MARK: - Private Helpers

    private func startDispatchLoop() {
        dispatchTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
            }
        }
    }

    private func sendWebhook(event: WebhookEvent, to subscription: WebhookSubscription) async {
        var request = URLRequest(url: subscription.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(event.type, forHTTPHeaderField: "X-Webhook-Event")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Webhook-ID")

        do {
            let encoder = JSONEncoder()
            let payload = WebhookPayload(event: event)
            request.httpBody = try encoder.encode(payload)

            let (_, response) = try await URLSession.shared.data(for: request)

            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode >= 400 {
                    await retryWebhook(event: event, subscription: subscription, attempts: 1)
                }
            }
        } catch {
            await retryWebhook(event: event, subscription: subscription, attempts: 1)
        }
    }

    private func retryWebhook(
        event: WebhookEvent,
        subscription: WebhookSubscription,
        attempts: Int
    ) async {
        guard attempts < 3 else { return }

        // Exponential backoff: 5s, 15s, 45s
        let delay = UInt64(pow(3, Double(attempts)) * 5 * 1_000_000_000)

        try? await Task.sleep(nanoseconds: delay)
        await sendWebhook(event: event, to: subscription)
    }
}

// MARK: - Types

public struct WebhookSubscription: Identifiable, Hashable, Codable {
    public let id: String
    public let endpoint: URL
    public let eventTypes: Set<String>
    public let createdAt: Date

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: WebhookSubscription, rhs: WebhookSubscription) -> Bool {
        lhs.id == rhs.id
    }
}

public struct WebhookEvent: Codable {
    public let type: String
    public let payload: [String: String]
    public let timestamp: Int

    public init(type: String, payload: [String: String], timestamp: Int) {
        self.type = type
        self.payload = payload
        self.timestamp = timestamp
    }
}

public struct WebhookPayload: Codable {
    public let event: WebhookEvent
    public let timestamp: Date
    public let version: String = "1.0"
}
