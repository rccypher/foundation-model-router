//
//  EmailMemoryExtractor.swift
//  Foundation Model Router
//
//  Extract memories from emails per category.
//  Implements FR-340, FR-331-333.
//

import Foundation
import Models
import Memory

// MARK: - Email Memory Extractor

/// Extract structured memories from emails based on category
public actor EmailMemoryExtractor {

    // MARK: - Properties

    private let store: MemoryStore
    private var processedEmailIds: Set<String> = []

    // MARK: - Initialization

    public init(store: MemoryStore) {
        self.store = store
    }

    // MARK: - Extraction

    /// Extract memories from an email
    /// - Parameters:
    ///   - email: Email to extract from
    ///   - disposabilityClass: Disposability classification
    /// - Returns: Array of extracted memories
    public func extract(email: Email, disposabilityClass: DisposabilityClass) async throws -> [Memory] {
        // Skip disposable emails unless they have high-value categories
        if disposabilityClass.isDisposable && disposabilityClass.confidence > 0.90 {
            return []
        }

        // Check if already processed
        if processedEmailIds.contains(email.messageId) {
            return try await handleDuplicate(email: email)
        }

        var memories: [Memory] = []

        // Classify email into categories
        let classifier = EmailClassifier()
        let categories = try await classifier.classify(email)

        // Extract memories for each category
        for category in categories where category.confidence > 0.5 {
            switch category.category {
            case EmailClassifier.actionItemCategory:
                if let memory = try await extractActionItem(email, category: category) {
                    memories.append(memory)
                }

            case EmailClassifier.referenceCategory:
                if let memory = try await extractReference(email, category: category) {
                    memories.append(memory)
                }

            case EmailClassifier.socialCategory:
                if let memory = try await extractSocial(email, category: category) {
                    memories.append(memory)
                }

            case EmailClassifier.financialCategory:
                if let memory = try await extractFinancial(email, category: category) {
                    memories.append(memory)
                }

            case EmailClassifier.administrativeCategory:
                if let memory = try await extractAdministrative(email, category: category) {
                    memories.append(memory)
                }

            default:
                break
            }
        }

        // Deduplicate across syncs
        let deduplicated = try await deduplicateAcrossSyncs(memories)

        // Insert memories into store
        for memory in deduplicated {
            try await store.insert(memory)
        }

        // Mark email as processed
        processedEmailIds.insert(email.messageId)

        return deduplicated
    }

    // MARK: - Category-Specific Extraction

    /// Extract action item memory
    private func extractActionItem(_ email: Email, category: EmailCategory) async throws -> Memory? {
        let content = "\(email.subject) \(email.snippet)"

        // Extract task information
        let taskDescription = email.subject
        var deadline: String?
        var owner: String?
        var priority = "normal"

        // Extract deadline
        let deadlinePatterns = [
            "by friday", "by monday", "by tuesday", "by wednesday", "by thursday",
            "by end of week", "by eod", "by tomorrow", "deadline:", "due:"
        ]

        for pattern in deadlinePatterns {
            if content.lowercased().contains(pattern) {
                deadline = pattern
                break
            }
        }

        // Extract owner from email
        owner = extractName(from: email.from)

        // Determine priority
        if content.lowercased().contains("urgent") || content.lowercased().contains("asap") || email.labels.contains("IMPORTANT") {
            priority = "high"
        }

        // Build structured content
        let structuredContent = """
        ACTION_ITEM:
        Task: \(taskDescription)
        Deadline: \(deadline ?? "not specified")
        Owner: \(owner ?? "unknown")
        Priority: \(priority)
        From: \(email.from)
        Date: \(formatDate(email.date))
        """

        return Memory(
            category: .project,  // Map to project category
            content: structuredContent,
            confidence: category.confidence,
            relevance: calculateRelevance(email: email, category: category),
            source: "email:\(email.messageId)",
            sourceTurnId: email.threadId
        )
    }

    /// Extract reference memory
    private func extractReference(_ email: Email, category: EmailCategory) async throws -> Memory? {
        let content = "\(email.subject) \(email.snippet) \(email.body)"

        // Extract links
        let links = extractLinks(from: content)

        // Extract key data points
        let keyData = category.keywords

        // Build structured content
        let structuredContent = """
        REFERENCE:
        Subject: \(email.subject)
        Links: \(links.joined(separator: ", "))
        Key Data: \(keyData.joined(separator: ", "))
        From: \(email.from)
        Date: \(formatDate(email.date))
        """

        return Memory(
            category: .fact,  // Map to fact category
            content: structuredContent,
            confidence: category.confidence,
            relevance: calculateRelevance(email: email, category: category),
            source: "email:\(email.messageId)",
            sourceTurnId: email.threadId
        )
    }

    /// Extract social memory
    private func extractSocial(_ email: Email, category: EmailCategory) async throws -> Memory? {
        let content = "\(email.subject) \(email.snippet)"

        // Extract person name
        let person = extractName(from: email.from) ?? email.from

        // Determine context from subject/body
        var context = "general communication"
        if content.lowercased().contains("coffee") {
            context = "coffee meeting"
        } else if content.lowercased().contains("lunch") {
            context = "lunch meeting"
        } else if content.lowercased().contains("congratulations") {
            context = "congratulations"
        }

        // Determine sentiment
        var sentiment = "neutral"
        if content.lowercased().contains("happy") || content.lowercased().contains("great") {
            sentiment = "positive"
        } else if content.lowercased().contains("sorry") || content.lowercased().contains("apologize") {
            sentiment = "apologetic"
        }

        // Build structured content
        let structuredContent = """
        SOCIAL:
        Person: \(person)
        Context: \(context)
        Sentiment: \(sentiment)
        Subject: \(email.subject)
        Date: \(formatDate(email.date))
        """

        return Memory(
            category: .relationshipNetwork,  // Map to relationship category
            content: structuredContent,
            confidence: category.confidence,
            relevance: calculateRelevance(email: email, category: category),
            source: "email:\(email.messageId)",
            sourceTurnId: email.threadId
        )
    }

    /// Extract financial memory
    private func extractFinancial(_ email: Email, category: EmailCategory) async throws -> Memory? {
        let content = "\(email.subject) \(email.snippet)"

        // Extract amount
        var amount: String?
        if let range = content.range(of: #"\$[\d,]+\.?\d*"#, options: .regularExpression) {
            amount = String(content[range])
        }

        // Determine type
        var type = "transaction"
        if content.lowercased().contains("invoice") {
            type = "invoice"
        } else if content.lowercased().contains("receipt") {
            type = "receipt"
        } else if content.lowercased().contains("payment") {
            type = "payment"
        } else if content.lowercased().contains("refund") {
            type = "refund"
        }

        // Build structured content
        let structuredContent = """
        FINANCIAL:
        Amount: \(amount ?? "not specified")
        Type: \(type)
        Subject: \(email.subject)
        From: \(email.from)
        Date: \(formatDate(email.date))
        """

        return Memory(
            category: .fact,  // Map to fact category
            content: structuredContent,
            confidence: category.confidence,
            relevance: calculateRelevance(email: email, category: category),
            source: "email:\(email.messageId)",
            sourceTurnId: email.threadId
        )
    }

    /// Extract administrative memory
    private func extractAdministrative(_ email: Email, category: EmailCategory) async throws -> Memory? {
        let content = "\(email.subject) \(email.snippet)"

        // Extract meeting name
        var meetingName = email.subject
        if meetingName.lowercased().contains("invitation:") {
            meetingName = meetingName.replacingOccurrences(of: "invitation:", with: "", options: .caseInsensitive).trimmingCharacters(in: .whitespaces)
        }

        // Extract time
        var time: String?
        if let range = content.range(of: #"\d{1,2}:\d{2}\s*(AM|PM|am|pm)?"#, options: .regularExpression) {
            time = String(content[range])
        }

        // Extract attendees
        let attendees = extractNames(from: email.to)

        // Build structured content
        let structuredContent = """
        ADMINISTRATIVE:
        Meeting: \(meetingName)
        Time: \(time ?? formatDate(email.date))
        Attendees: \(attendees.joined(separator: ", "))
        From: \(email.from)
        Date: \(formatDate(email.date))
        """

        return Memory(
            category: .decisionContext,  // Map to decision context category
            content: structuredContent,
            confidence: category.confidence,
            relevance: calculateRelevance(email: email, category: category),
            source: "email:\(email.messageId)",
            sourceTurnId: email.threadId
        )
    }

    // MARK: - Deduplication

    /// Handle duplicate email (already processed)
    /// Update relevance (recency boost), don't create duplicate
    private func handleDuplicate(email: Email) async throws -> [Memory] {
        // Find existing memories for this email
        let existingMemories = try await store.searchFreetext(email.messageId)

        // Boost relevance for recent re-sync
        for memory in existingMemories {
            var updated = memory
            updated.relevance = min(1.0, memory.relevance + 0.05)
            updated.lastReferencedAt = Int(Date().timeIntervalSince1970)
            // Update memory in store
            try await store.update(updated)
        }

        return existingMemories
    }

    /// Deduplicate memories across syncs
    private func deduplicateAcrossSyncs(_ memories: [Memory]) async throws -> [Memory] {
        var deduplicated: [Memory] = []

        for memory in memories {
            // Search for similar memories by category
            let categoryMemories = try await store.queryByCategory(memory.category)

            // Check if any are too similar (similarity > 0.8 heuristic)
            let isDuplicate = categoryMemories.contains { existing in
                calculateSimilarity(existing.content, memory.content) > 0.8
            }

            if !isDuplicate {
                deduplicated.append(memory)
            }
        }

        return deduplicated
    }

    // MARK: - Utilities

    /// Calculate relevance score based on recency and category importance
    private func calculateRelevance(email: Email, category: EmailCategory) -> Double {
        // Base relevance from category confidence
        var relevance = category.confidence

        // Recency boost (emails from last 7 days get +0.2)
        let daysSinceEmail = Date().timeIntervalSince(email.date) / (24 * 60 * 60)
        if daysSinceEmail < 7 {
            relevance += 0.2
        } else if daysSinceEmail < 30 {
            relevance += 0.1
        }

        // Category importance
        if category.category == EmailClassifier.actionItemCategory {
            relevance += 0.1  // Action items are more important
        }

        // Label boost
        if email.labels.contains("IMPORTANT") || email.labels.contains("STARRED") {
            relevance += 0.15
        }

        return min(1.0, relevance)
    }

    /// Extract name from email address
    private func extractName(from emailAddress: String) -> String? {
        // Try to extract name from "Name <email@domain.com>" format
        if let range = emailAddress.range(of: #"^([^<]+)\s*<"#, options: .regularExpression) {
            var name = String(emailAddress[range])
            name = name.replacingOccurrences(of: "<", with: "").trimmingCharacters(in: .whitespaces)
            return name
        }

        // Fallback: extract from email address before @
        if let atIndex = emailAddress.firstIndex(of: "@") {
            let username = String(emailAddress[..<atIndex])
            return username.replacingOccurrences(of: ".", with: " ").capitalized
        }

        return nil
    }

    /// Extract multiple names from email address list
    private func extractNames(from emailAddresses: String) -> [String] {
        let addresses = emailAddresses.components(separatedBy: ",")
        return addresses.compactMap { extractName(from: $0.trimmingCharacters(in: .whitespaces)) }
    }

    /// Extract URLs from content
    private func extractLinks(from content: String) -> [String] {
        var links: [String] = []

        let patterns = ["https://[^\\s]+", "http://[^\\s]+"]

        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let matches = regex.matches(in: content, range: NSRange(content.startIndex..., in: content))

                for match in matches {
                    if let range = Range(match.range, in: content) {
                        links.append(String(content[range]))
                    }
                }
            }
        }

        return links
    }

    /// Format date for human readability
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// Calculate similarity between two strings (simple Jaccard similarity)
    private func calculateSimilarity(_ str1: String, _ str2: String) -> Double {
        let words1 = Set(str1.lowercased().components(separatedBy: .whitespaces))
        let words2 = Set(str2.lowercased().components(separatedBy: .whitespaces))

        let intersection = words1.intersection(words2)
        let union = words1.union(words2)

        guard union.count > 0 else { return 0.0 }

        return Double(intersection.count) / Double(union.count)
    }

    /// Clear processed email cache
    public func clearCache() {
        processedEmailIds.removeAll()
    }
}
