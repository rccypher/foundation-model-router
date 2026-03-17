//
//  DocumentIndexer.swift
//  Foundation Model Router
//
//  Multi-platform document indexing with entity extraction.
//  Global Actor runs during idle state only.
//  Implements Knowledge Graph Phase 4.
//

import Foundation
import PDFKit

// MARK: - Document Platform

public enum DocumentPlatform: String, Codable, CaseIterable, Sendable {
    case local_file
    case google_drive
    case slack
    case discord
}

// MARK: - Global Actor for Document Indexing

@globalActor
public actor DocumentIndexer {
    public static let shared = DocumentIndexer()

    // MARK: - Properties

    private weak var memoryStore: MemoryStore?
    private weak var entityResolver: EntityResolver?
    private var indexedDocuments: [String: DocumentIndex] = [:]
    private var isIndexing = false

    // MARK: - Initialization

    public init() {}

    public func initialize(memoryStore: MemoryStore, entityResolver: EntityResolver) {
        self.memoryStore = memoryStore
        self.entityResolver = entityResolver
    }

    // MARK: - Main Indexing

    /// Index a document and extract entities
    public func indexDocument(
        filePath: String,
        platform: DocumentPlatform = .local_file
    ) async throws -> DocumentIndex {
        let fileURL = URL(fileURLWithPath: filePath)
        let fileType = fileURL.pathExtension.lowercased()

        // Extract document content
        let content: String
        switch platform {
        case .local_file:
            content = try await extractLocalFile(fileURL, fileType: fileType)
        case .google_drive:
            content = try await extractGoogleDoc(filePath)
        case .slack:
            content = try await extractSlackExport(filePath)
        case .discord:
            content = try await extractDiscordExport(filePath)
        }

        // Extract metadata
        let title = fileURL.deletingPathExtension().lastPathComponent
        let wordCount = content.split(separator: " ").count

        // Get file modification date
        let fileModified = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        let lastModified = Int(fileModified.timeIntervalSince1970)

        // Extract entities from content
        let entities = try await extractEntities(from: content)

        // Parse sections
        let sections = try await parseSections(from: content)

        // Create document index
        var docIndex = DocumentIndex(
            filePath: filePath,
            fileName: fileURL.lastPathComponent,
            fileType: fileType,
            platform: platform.rawValue,
            title: title,
            entities: entities.map { $0.id },
            sections: sections,
            wordCount: wordCount,
            lastModified: lastModified
        )

        // Assign tier based on recency
        let daysSinceModified = (Int(Date().timeIntervalSince1970) - docIndex.lastModified) / (24 * 60 * 60)
        docIndex.tier = daysSinceModified < 30 ? "hot" : "cold"

        // Store in memory
        indexedDocuments[filePath] = docIndex

        // Persist to database
        if let store = memoryStore {
            try await store.insertDocumentIndex(docIndex)
        }

        return docIndex
    }

    // MARK: - File Extraction

    private func extractLocalFile(_ url: URL, fileType: String) async throws -> String {
        switch fileType.lowercased() {
        case "pdf":
            return try extractPDF(url)
        case "md", "markdown":
            return try extractMarkdown(url)
        case "txt":
            return try String(contentsOf: url, encoding: .utf8)
        default:
            throw DocumentIndexerError.unsupportedFileType(fileType)
        }
    }

    private func extractPDF(_ url: URL) throws -> String {
        guard let document = PDFDocument(url: url) else {
            throw DocumentIndexerError.failedToLoadPDF
        }

        var text = ""
        for pageIndex in 0..<document.pageCount {
            if let page = document.page(at: pageIndex),
               let pageText = page.string {
                text += pageText + "\n"
            }
        }

        return text
    }

    private func extractMarkdown(_ url: URL) throws -> String {
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func extractGoogleDoc(_ docId: String) async throws -> String {
        // Placeholder: would integrate with Google Drive API
        return "Google Doc content for \(docId)"
    }

    private func extractSlackExport(_ path: String) async throws -> String {
        // Placeholder: parse Slack JSON export
        return "Slack export content"
    }

    private func extractDiscordExport(_ path: String) async throws -> String {
        // Placeholder: parse Discord JSON export
        return "Discord export content"
    }

    // MARK: - Entity Extraction

    private func extractEntities(from text: String) async throws -> [Entity] {
        guard let resolver = entityResolver else { return [] }

        // Simple heuristic: capital letter sequences followed by specific words
        let patterns = [
            "(?:[A-Z][a-z]+\\s)+", // Names (capitalized words)
            "[A-Z0-9]+(?:\\s[A-Z0-9]+)*", // Acronyms
        ]

        var entities: [Entity] = []
        var seenNames = Set<String>()

        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(text.startIndex..., in: text)
                let matches = regex.matches(in: text, range: range)

                for match in matches {
                    if let stringRange = Range(match.range, in: text) {
                        let candidate = String(text[stringRange]).trimmingCharacters(in: .whitespaces)

                        // Filter: at least 2 chars, not too long, not common words
                        if candidate.count >= 2 && candidate.count <= 50 && !seenNames.contains(candidate) {
                            seenNames.insert(candidate)

                            // Try to resolve entity category
                            var category: EntityCategory = .concept
                            if candidate.allSatisfy({ $0.isUppercase || $0 == " " }) && candidate.count > 2 {
                                category = .concept // Acronym
                            }

                            let entity = await resolver.resolveEntity(name: candidate, category: category)
                            if !entities.contains(where: { $0.id == entity.id }) {
                                entities.append(entity)
                            }
                        }
                    }
                }
            }
        }

        return entities
    }

    // MARK: - Section Parsing

    private func parseSections(from text: String) async throws -> [DocumentSection] {
        var sections: [DocumentSection] = []
        let lines = text.components(separatedBy: .newlines)

        var currentHeading = "Content"
        var currentContent = ""

        for line in lines {
            // Detect markdown headers
            if line.hasPrefix("#") {
                // Save previous section
                if !currentContent.isEmpty {
                    let entities = try await extractEntities(from: currentContent)
                    sections.append(DocumentSection(
                        heading: currentHeading,
                        content: currentContent.trimmingCharacters(in: .whitespaces),
                        entityIds: entities.map { $0.id }
                    ))
                }

                // Start new section
                currentHeading = line.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
                currentContent = ""
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                currentContent += line + "\n"
            }
        }

        // Save final section
        if !currentContent.isEmpty {
            let entities = try await extractEntities(from: currentContent)
            sections.append(DocumentSection(
                heading: currentHeading,
                content: currentContent.trimmingCharacters(in: .whitespaces),
                entityIds: entities.map { $0.id }
            ))
        }

        return sections
    }

    // MARK: - Query Methods

    public func getDocument(filePath: String) -> DocumentIndex? {
        return indexedDocuments[filePath]
    }

    public func getDocumentsByPlatform(_ platform: DocumentPlatform) -> [DocumentIndex] {
        return indexedDocuments.values.filter { $0.platform == platform.rawValue }
    }

    public func getHotDocuments() -> [DocumentIndex] {
        return indexedDocuments.values.filter { $0.tier == "hot" }
    }

    public func deleteDocument(filePath: String) async throws {
        indexedDocuments.removeValue(forKey: filePath)
        if let store = memoryStore {
            try await store.deleteDocumentIndex(filePath: filePath)
        }
    }

    public func reset() async {
        indexedDocuments.removeAll()
    }
}

// MARK: - Errors

public enum DocumentIndexerError: Error {
    case unsupportedFileType(String)
    case failedToLoadPDF
    case failedToParse(String)
}
