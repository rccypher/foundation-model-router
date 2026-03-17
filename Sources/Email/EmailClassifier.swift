//
//  EmailClassifier.swift
//  Foundation Model Router
//
//  Classify emails into Disposable vs High-Value and 5 categories.
//  Implements FR-330-323.
//

import Foundation
import Models
import Providers

// MARK: - Classification Types

/// Disposability classification for emails
public enum DisposabilityClass: Sendable, Equatable {
    case disposable(confidence: Double)
    case highValue(confidence: Double)

    public var confidence: Double {
        switch self {
        case .disposable(let conf), .highValue(let conf):
            return conf
        }
    }

    public var isDisposable: Bool {
        if case .disposable = self {
            return true
        }
        return false
    }
}

/// Email category classification
public struct EmailCategory: Sendable, Equatable {
    public let category: String
    public let confidence: Double
    public let keywords: [String]

    public init(category: String, confidence: Double, keywords: [String]) {
        self.category = category
        self.confidence = confidence
        self.keywords = keywords
    }
}

// MARK: - Email Classifier

/// Actor for classifying emails using Tier 1 + heuristic fallback
public actor EmailClassifier {

    // MARK: - Constants

    private let disposabilityThreshold = 0.90  // Only discard if confidence > 0.90
    private let timeoutSeconds: TimeInterval = 5.0

    // Known categories
    public static let actionItemCategory = "action_item"
    public static let referenceCategory = "reference"
    public static let socialCategory = "social"
    public static let financialCategory = "financial"
    public static let administrativeCategory = "administrative"

    // MARK: - Properties

    private let providerFactory: ProviderFactory?

    // MARK: - Initialization

    public init(providerFactory: ProviderFactory? = nil) {
        self.providerFactory = providerFactory
    }

    // MARK: - Public Methods

    /// Classify email as disposable or high-value
    /// - Parameter email: Email to classify
    /// - Returns: DisposabilityClass with confidence score
    public func classifyDisposability(_ email: Email) async throws -> DisposabilityClass {
        // Try Tier 1 classification first if available
        if #available(macOS 26, *), let factory = providerFactory {
            if let tier1Result = try? await classifyWithTier1(email, factory: factory) {
                return tier1Result
            }
        }

        // Fallback to heuristic classification
        return classifyHeuristic(email)
    }

    /// Classify email into 5 categories
    /// - Parameter email: Email to classify
    /// - Returns: Array of EmailCategory (can be multiple categories)
    public func classify(_ email: Email) async throws -> [EmailCategory] {
        var categories: [EmailCategory] = []

        // Check each category
        if let actionItem = classifyActionItem(email) {
            categories.append(actionItem)
        }

        if let reference = classifyReference(email) {
            categories.append(reference)
        }

        if let social = classifySocial(email) {
            categories.append(social)
        }

        if let financial = classifyFinancial(email) {
            categories.append(financial)
        }

        if let administrative = classifyAdministrative(email) {
            categories.append(administrative)
        }

        return categories
    }

    // MARK: - Tier 1 Classification

    @available(macOS 26, *)
    private func classifyWithTier1(_ email: Email, factory: ProviderFactory) async throws -> DisposabilityClass {
        let prompt = buildClassificationPrompt(email: email)

        let provider = try await factory.provider(for: .tier1)

        let messages = [Message(role: .user, content: prompt)]

        let responseText = try await withTimeout(seconds: timeoutSeconds) {
            var fullResponse = ""
            let stream = try await provider.sendQuery(
                messages: messages,
                systemPrompt: "You are an email classifier. Determine if emails are disposable or high-value.",
                maxTokens: 200,
                temperature: 0.1
            )

            for try await chunk in stream {
                if case .token(let text) = chunk {
                    fullResponse += text
                }
            }

            return fullResponse
        }

        return parseClassificationResponse(responseText)
    }

    /// Build classification prompt for Tier 1
    private func buildClassificationPrompt(email: Email) -> String {
        return """
        Classify this email as DISPOSABLE or HIGH_VALUE.

        DISPOSABLE: marketing, promotions, newsletters, automated notifications, receipts, bank statements
        HIGH_VALUE: work projects, important decisions, personal relationships, action items, references

        From: \(email.from)
        Subject: \(email.subject)
        Labels: \(email.labels.joined(separator: ", "))
        Snippet: \(email.snippet)

        Respond with: DISPOSABLE <confidence> or HIGH_VALUE <confidence>
        Confidence should be 0.0-1.0
        """
    }

    /// Parse Tier 1 classification response
    private func parseClassificationResponse(_ response: String) -> DisposabilityClass {
        let cleaned = response.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        if cleaned.contains("DISPOSABLE") {
            let confidence = extractConfidence(from: cleaned) ?? 0.8
            return .disposable(confidence: confidence)
        } else if cleaned.contains("HIGH_VALUE") || cleaned.contains("HIGHVALUE") {
            let confidence = extractConfidence(from: cleaned) ?? 0.7
            return .highValue(confidence: confidence)
        }

        // Default to high-value with low confidence if unclear
        return .highValue(confidence: 0.5)
    }

    /// Extract confidence score from response
    private func extractConfidence(from text: String) -> Double? {
        // Look for patterns like "0.85" or "0.9"
        let pattern = #"0?\.\d+"#
        if let range = text.range(of: pattern, options: .regularExpression) {
            let scoreText = String(text[range])
            return Double(scoreText)
        }
        return nil
    }

    // MARK: - Heuristic Classification

    /// Heuristic disposability classification
    private func classifyHeuristic(_ email: Email) -> DisposabilityClass {
        let content = "\(email.from) \(email.subject) \(email.snippet)".lowercased()

        // Disposable keywords
        let disposableKeywords = [
            "marketing", "promotional", "unsubscribe", "bank statement",
            "receipt", "alert", "notification", "newsletter", "digest",
            "no-reply", "noreply", "automated", "confirmation",
            "subscription", "update", "announcement", "reminder"
        ]

        // High-value keywords
        let highValueKeywords = [
            "team", "project", "meeting", "decision", "deadline",
            "review", "feedback", "urgent", "important", "action required",
            "please", "discuss", "proposal", "agreement", "contract"
        ]

        var disposableScore = 0.0
        var highValueScore = 0.0

        for keyword in disposableKeywords {
            if content.contains(keyword) {
                disposableScore += 1.0
            }
        }

        for keyword in highValueKeywords {
            if content.contains(keyword) {
                highValueScore += 1.0
            }
        }

        // Check labels
        if email.labels.contains("CATEGORY_PROMOTIONS") || email.labels.contains("CATEGORY_UPDATES") {
            disposableScore += 2.0
        }

        if email.labels.contains("IMPORTANT") || email.labels.contains("STARRED") {
            highValueScore += 3.0
        }

        // Check from address
        if email.from.contains("no-reply") || email.from.contains("noreply") {
            disposableScore += 1.5
        }

        // Normalize scores
        let total = disposableScore + highValueScore
        if total > 0 {
            disposableScore = disposableScore / total
            highValueScore = highValueScore / total

            if disposableScore > highValueScore {
                return .disposable(confidence: min(0.95, 0.5 + disposableScore * 0.4))
            } else {
                return .highValue(confidence: min(0.95, 0.5 + highValueScore * 0.4))
            }
        }

        // Default to high-value if uncertain
        return .highValue(confidence: 0.6)
    }

    // MARK: - Category Classification

    /// Classify as action item
    private func classifyActionItem(_ email: Email) -> EmailCategory? {
        let content = "\(email.subject) \(email.snippet)".lowercased()

        let keywords = [
            "action required", "please", "deadline", "by friday", "by monday",
            "urgent", "asap", "need", "required", "must", "todo", "to do"
        ]

        var matchedKeywords: [String] = []
        var score = 0.0

        for keyword in keywords {
            if content.contains(keyword) {
                matchedKeywords.append(keyword)
                score += 1.0
            }
        }

        if email.labels.contains("IMPORTANT") {
            score += 0.5
        }

        if score > 0 {
            let confidence = min(0.95, 0.4 + (score / Double(keywords.count)) * 0.6)
            return EmailCategory(
                category: Self.actionItemCategory,
                confidence: confidence,
                keywords: matchedKeywords
            )
        }

        return nil
    }

    /// Classify as reference
    private func classifyReference(_ email: Email) -> EmailCategory? {
        let content = "\(email.subject) \(email.snippet)".lowercased()

        let keywords = [
            "see attached", "check this", "https://", "http://",
            "documentation", "reference", "guide", "manual",
            "link", "attachment", "fyi", "for your information"
        ]

        var matchedKeywords: [String] = []
        var score = 0.0

        for keyword in keywords {
            if content.contains(keyword) {
                matchedKeywords.append(keyword)
                score += 1.0
            }
        }

        if score > 0 {
            let confidence = min(0.95, 0.4 + (score / Double(keywords.count)) * 0.6)
            return EmailCategory(
                category: Self.referenceCategory,
                confidence: confidence,
                keywords: matchedKeywords
            )
        }

        return nil
    }

    /// Classify as social
    private func classifySocial(_ email: Email) -> EmailCategory? {
        let content = "\(email.subject) \(email.snippet)".lowercased()

        let keywords = [
            "hope you're well", "coffee", "looking forward", "catch up",
            "how are you", "thanks", "thank you", "appreciate",
            "congratulations", "happy", "sorry", "condolences"
        ]

        var matchedKeywords: [String] = []
        var score = 0.0

        for keyword in keywords {
            if content.contains(keyword) {
                matchedKeywords.append(keyword)
                score += 1.0
            }
        }

        // Personal emails often don't have promotional labels
        if !email.labels.contains("CATEGORY_PROMOTIONS") && !email.labels.contains("CATEGORY_UPDATES") {
            score += 0.5
        }

        if score > 0 {
            let confidence = min(0.95, 0.3 + (score / Double(keywords.count)) * 0.7)
            return EmailCategory(
                category: Self.socialCategory,
                confidence: confidence,
                keywords: matchedKeywords
            )
        }

        return nil
    }

    /// Classify as financial
    private func classifyFinancial(_ email: Email) -> EmailCategory? {
        let content = "\(email.subject) \(email.snippet)".lowercased()

        let keywords = [
            "$", "invoice", "payment", "refund", "budget",
            "expense", "charge", "bill", "transaction",
            "balance", "account", "receipt", "purchase"
        ]

        var matchedKeywords: [String] = []
        var score = 0.0

        for keyword in keywords {
            if content.contains(keyword) {
                matchedKeywords.append(keyword)
                score += 1.0
            }
        }

        // Check for dollar amounts
        if content.range(of: #"\$\d+"#, options: .regularExpression) != nil {
            matchedKeywords.append("$amount")
            score += 1.5
        }

        if score > 0 {
            let confidence = min(0.95, 0.5 + (score / Double(keywords.count)) * 0.5)
            return EmailCategory(
                category: Self.financialCategory,
                confidence: confidence,
                keywords: matchedKeywords
            )
        }

        return nil
    }

    /// Classify as administrative
    private func classifyAdministrative(_ email: Email) -> EmailCategory? {
        let content = "\(email.subject) \(email.snippet)".lowercased()

        let keywords = [
            "meeting", "calendar", "attendees", "scheduled",
            "invite", "rsvp", "appointment", "conference",
            "zoom", "teams", "webex", "call", "agenda"
        ]

        var matchedKeywords: [String] = []
        var score = 0.0

        for keyword in keywords {
            if content.contains(keyword) {
                matchedKeywords.append(keyword)
                score += 1.0
            }
        }

        // Check for date/time patterns
        if content.range(of: #"\d{1,2}:\d{2}"#, options: .regularExpression) != nil {
            matchedKeywords.append("time")
            score += 0.5
        }

        if score > 0 {
            let confidence = min(0.95, 0.4 + (score / Double(keywords.count)) * 0.6)
            return EmailCategory(
                category: Self.administrativeCategory,
                confidence: confidence,
                keywords: matchedKeywords
            )
        }

        return nil
    }
}

// MARK: - Timeout Utility

/// Execute async task with timeout
private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }

        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw TimeoutError()
        }

        let result = try await group.next()!

        group.cancelAll()

        return result
    }
}

private struct TimeoutError: Error {}
