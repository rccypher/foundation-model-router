//
//  GmailFetcher.swift
//  Foundation Model Router
//
//  Fetch emails from Gmail API with incremental sync.
//  Implements FR-320, FR-313-314.
//

import Foundation

// MARK: - Email Model

/// Represents a Gmail email with metadata and content
public struct Email: Sendable, Equatable, Codable {
    public let messageId: String
    public let threadId: String
    public let from: String
    public let to: String
    public let subject: String
    public let date: Date
    public let snippet: String
    public let body: String  // plaintext
    public let labels: [String]
    public let isUnread: Bool
    public let isStarred: Bool

    public init(
        messageId: String,
        threadId: String,
        from: String,
        to: String,
        subject: String,
        date: Date,
        snippet: String,
        body: String,
        labels: [String],
        isUnread: Bool,
        isStarred: Bool
    ) {
        self.messageId = messageId
        self.threadId = threadId
        self.from = from
        self.to = to
        self.subject = subject
        self.date = date
        self.snippet = snippet
        self.body = body
        self.labels = labels
        self.isUnread = isUnread
        self.isStarred = isStarred
    }
}

// MARK: - Gmail Fetcher

/// Actor for fetching emails from Gmail API
public actor GmailFetcher {

    // MARK: - Constants

    private let baseURL = "https://www.googleapis.com/gmail/v1/users/me"
    private let maxResultsPerBatch = 50
    private let defaultLookbackDays = 180

    // MARK: - Properties

    private var seenMessageIds: Set<String> = []

    // MARK: - Initialization

    public init() {}

    // MARK: - Fetch Emails

    /// Fetch emails from Gmail since a specific date
    /// - Parameters:
    ///   - from: Start date for fetching emails
    ///   - accessToken: Valid Gmail access token
    ///   - lookbackDays: Maximum days to look back (default: 180)
    /// - Returns: Array of Email objects
    /// - Throws: GmailFetcherError if fetch fails
    public func fetchEmails(from: Date, accessToken: String, lookbackDays: Int = 180) async throws -> [Email] {
        // Build query string for Gmail API
        let query = buildQuery(from: from)

        // Fetch message IDs matching query
        let messageIds = try await fetchMessageIds(query: query, accessToken: accessToken)

        // Deduplicate based on already seen IDs
        let newMessageIds = messageIds.filter { !seenMessageIds.contains($0) }

        // Fetch full message details in batches
        var emails: [Email] = []

        for messageId in newMessageIds.prefix(maxResultsPerBatch) {
            if let email = try await fetchEmail(messageId: messageId, accessToken: accessToken) {
                emails.append(email)
                seenMessageIds.insert(messageId)
            }
        }

        return emails
    }

    /// Fetch all messages in a thread
    /// - Parameters:
    ///   - threadId: Gmail thread ID
    ///   - accessToken: Valid Gmail access token
    /// - Returns: Array of Email objects in the thread
    /// - Throws: GmailFetcherError if fetch fails
    public func fetchThread(threadId: String, accessToken: String) async throws -> [Email] {
        let url = URL(string: "\(baseURL)/threads/\(threadId)?format=full")!

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GmailFetcherError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw GmailFetcherError.apiFailed(statusCode: httpResponse.statusCode)
        }

        let threadResponse = try JSONDecoder().decode(ThreadResponse.self, from: data)

        var emails: [Email] = []

        for messageData in threadResponse.messages {
            if let email = parseEmail(from: messageData) {
                emails.append(email)
            }
        }

        return emails
    }

    /// Parse HTML email body to plaintext
    /// - Parameter htmlContent: HTML content from email
    /// - Returns: Plaintext content
    public func parseEmailBody(_ htmlContent: String) -> String {
        // Remove HTML tags using regex
        var text = htmlContent

        // Remove script and style content
        text = text.replacingOccurrences(
            of: "<script[^>]*>[\\s\\S]*?</script>",
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: "<style[^>]*>[\\s\\S]*?</style>",
            with: "",
            options: .regularExpression
        )

        // Remove HTML tags
        text = text.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )

        // Decode HTML entities
        text = decodeHTMLEntities(text)

        // Clean up whitespace
        text = text.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        return text
    }

    /// Clear seen message IDs cache
    public func clearCache() {
        seenMessageIds.removeAll()
    }

    // MARK: - Private Methods

    /// Build Gmail API query string
    private func buildQuery(from: Date) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd"
        let dateString = dateFormatter.string(from: from)

        return "after:\(dateString)"
    }

    /// Fetch message IDs matching a query
    private func fetchMessageIds(query: String, accessToken: String) async throws -> [String] {
        var allMessageIds: [String] = []
        var pageToken: String?

        // Paginate through results
        repeat {
            var components = URLComponents(string: "\(baseURL)/messages")!
            var queryItems = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "maxResults", value: String(maxResultsPerBatch))
            ]

            if let token = pageToken {
                queryItems.append(URLQueryItem(name: "pageToken", value: token))
            }

            components.queryItems = queryItems

            guard let url = components.url else {
                throw GmailFetcherError.invalidURL
            }

            var request = URLRequest(url: url)
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw GmailFetcherError.invalidResponse
            }

            guard httpResponse.statusCode == 200 else {
                throw GmailFetcherError.apiFailed(statusCode: httpResponse.statusCode)
            }

            let listResponse = try JSONDecoder().decode(MessagesListResponse.self, from: data)

            if let messages = listResponse.messages {
                allMessageIds.append(contentsOf: messages.map { $0.id })
            }

            pageToken = listResponse.nextPageToken

            // Limit to maxResultsPerBatch total
            if allMessageIds.count >= maxResultsPerBatch {
                break
            }

        } while pageToken != nil

        return allMessageIds
    }

    /// Fetch a single email by message ID
    private func fetchEmail(messageId: String, accessToken: String) async throws -> Email? {
        let url = URL(string: "\(baseURL)/messages/\(messageId)?format=full")!

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GmailFetcherError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw GmailFetcherError.apiFailed(statusCode: httpResponse.statusCode)
        }

        let messageData = try JSONDecoder().decode(MessageData.self, from: data)

        return parseEmail(from: messageData)
    }

    /// Parse email from Gmail API message data
    private func parseEmail(from messageData: MessageData) -> Email? {
        let headers = messageData.payload.headers

        guard let from = headers.first(where: { $0.name.lowercased() == "from" })?.value,
              let to = headers.first(where: { $0.name.lowercased() == "to" })?.value,
              let subject = headers.first(where: { $0.name.lowercased() == "subject" })?.value,
              let dateString = headers.first(where: { $0.name.lowercased() == "date" })?.value,
              let date = parseDate(dateString) else {
            return nil
        }

        // Extract body
        let body = extractBody(from: messageData.payload)

        // Extract labels
        let labels = messageData.labelIds ?? []

        // Check if unread or starred
        let isUnread = labels.contains("UNREAD")
        let isStarred = labels.contains("STARRED")

        return Email(
            messageId: messageData.id,
            threadId: messageData.threadId,
            from: from,
            to: to,
            subject: subject,
            date: date,
            snippet: messageData.snippet,
            body: body,
            labels: labels,
            isUnread: isUnread,
            isStarred: isStarred
        )
    }

    /// Extract email body from message payload
    private func extractBody(from payload: MessagePayload) -> String {
        // Try to get plaintext body first
        if let plaintext = extractPart(from: payload, mimeType: "text/plain") {
            return plaintext
        }

        // Fall back to HTML and convert
        if let html = extractPart(from: payload, mimeType: "text/html") {
            return parseEmailBody(html)
        }

        // If multipart, recursively search parts
        if let parts = payload.parts {
            for part in parts {
                if let body = extractBodyFromPart(part) {
                    return body
                }
            }
        }

        return ""
    }

    /// Extract body from a message part
    private func extractBodyFromPart(_ part: MessagePart) -> String? {
        if part.mimeType == "text/plain", let data = part.body.data {
            return decodeBase64URLSafe(data)
        }

        if part.mimeType == "text/html", let data = part.body.data {
            let html = decodeBase64URLSafe(data)
            return parseEmailBody(html)
        }

        // Recursively search nested parts
        if let parts = part.parts {
            for nestedPart in parts {
                if let body = extractBodyFromPart(nestedPart) {
                    return body
                }
            }
        }

        return nil
    }

    /// Extract a specific MIME type part from payload
    private func extractPart(from payload: MessagePayload, mimeType: String) -> String? {
        if payload.mimeType == mimeType, let data = payload.body.data {
            return decodeBase64URLSafe(data)
        }

        if let parts = payload.parts {
            for part in parts {
                if part.mimeType == mimeType, let data = part.body.data {
                    return decodeBase64URLSafe(data)
                }
            }
        }

        return nil
    }

    /// Decode base64url-safe string
    private func decodeBase64URLSafe(_ base64String: String) -> String {
        var base64 = base64String
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        // Add padding if needed
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }

        guard let data = Data(base64Encoded: base64),
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }

        return string
    }

    /// Parse date string from email header
    private func parseDate(_ dateString: String) -> Date? {
        // Try RFC 2822 format
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        formatter.locale = Locale(identifier: "en_US_POSIX")

        if let date = formatter.date(from: dateString) {
            return date
        }

        // Try alternative formats
        let formats = [
            "dd MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm Z"
        ]

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: dateString) {
                return date
            }
        }

        return nil
    }

    /// Decode HTML entities
    private func decodeHTMLEntities(_ text: String) -> String {
        var decoded = text

        let entities: [String: String] = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&apos;": "'",
            "&nbsp;": " ",
            "&#39;": "'"
        ]

        for (entity, replacement) in entities {
            decoded = decoded.replacingOccurrences(of: entity, with: replacement)
        }

        return decoded
    }
}

// MARK: - Gmail API Response Models

private struct MessagesListResponse: Codable {
    let messages: [MessageReference]?
    let nextPageToken: String?
}

private struct MessageReference: Codable {
    let id: String
    let threadId: String
}

private struct ThreadResponse: Codable {
    let id: String
    let messages: [MessageData]
}

private struct MessageData: Codable {
    let id: String
    let threadId: String
    let labelIds: [String]?
    let snippet: String
    let payload: MessagePayload
}

private struct MessagePayload: Codable {
    let mimeType: String
    let headers: [MessageHeader]
    let body: MessageBody
    let parts: [MessagePart]?
}

private struct MessagePart: Codable {
    let mimeType: String
    let body: MessageBody
    let parts: [MessagePart]?
}

private struct MessageHeader: Codable {
    let name: String
    let value: String
}

private struct MessageBody: Codable {
    let data: String?
    let size: Int?
}

// MARK: - Gmail Fetcher Errors

public enum GmailFetcherError: Error, LocalizedError {
    case invalidURL
    case invalidResponse
    case apiFailed(statusCode: Int)
    case decodingFailed
    case noMessagesFound

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid Gmail API URL"
        case .invalidResponse:
            return "Invalid response from Gmail API"
        case .apiFailed(let statusCode):
            return "Gmail API request failed with status code: \(statusCode)"
        case .decodingFailed:
            return "Failed to decode Gmail API response"
        case .noMessagesFound:
            return "No messages found matching query"
        }
    }
}
