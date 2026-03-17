//
//  DocumentIndex.swift
//  Foundation Model Router
//
//  Document metadata and section-level indexing.
//  Implements Knowledge Graph Phase 4.
//

import Foundation
import GRDB

// MARK: - Document Section

/// Section within a document with entity references
public struct DocumentSection: Codable, Sendable {
    public var heading: String
    public var content: String
    public var entityIds: [String] // References to entities

    public init(heading: String, content: String, entityIds: [String] = []) {
        self.heading = heading
        self.content = content
        self.entityIds = entityIds
    }
}

// MARK: - Document Index

/// Indexed document metadata
public struct DocumentIndex: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var filePath: String
    public var fileName: String
    public var fileType: String
    public var platform: String
    public var title: String
    public var summary: String?
    public var entities: [String] // Entity IDs referenced
    public var sections: [DocumentSection]
    public var wordCount: Int
    public var lastModified: Int
    public var indexedAt: Int
    public var tier: String // "hot" or "cold"
    public var createdAt: Int

    public init(
        id: String = UUID().uuidString,
        filePath: String,
        fileName: String,
        fileType: String,
        platform: String = "local_file",
        title: String,
        summary: String? = nil,
        entities: [String] = [],
        sections: [DocumentSection] = [],
        wordCount: Int,
        lastModified: Int,
        indexedAt: Int = Int(Date().timeIntervalSince1970),
        tier: String = "hot",
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.filePath = filePath
        self.fileName = fileName
        self.fileType = fileType
        self.platform = platform
        self.title = title
        self.summary = summary
        self.entities = entities
        self.sections = sections
        self.wordCount = wordCount
        self.lastModified = lastModified
        self.indexedAt = indexedAt
        self.tier = tier
        self.createdAt = createdAt
    }

    // MARK: - Computed Properties

    /// Whether this document is frequently used (hot tier)
    public var isHotTier: Bool {
        return tier == "hot"
    }

    /// Formatted summary for context injection
    public var formattedSummary: String {
        if let summary = summary {
            return summary
        }

        // Generate from first section
        if let firstSection = sections.first {
            return firstSection.content.prefix(200) + "..."
        }

        return "Document: \(title)"
    }

    /// All text content concatenated
    public var fullContent: String {
        return sections.map { $0.content }.joined(separator: "\n\n")
    }
}
