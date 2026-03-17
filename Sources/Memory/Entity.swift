//
//  Entity.swift
//  Foundation Model Router
//
//  Canonical entity representation with alias resolution and conflict detection.
//  Implements Knowledge Graph Phase 1.
//

import Foundation
import GRDB

// MARK: - Entity Category

/// Categories for classifying entities in the knowledge graph
public enum EntityCategory: String, Codable, CaseIterable, Sendable {
    case person
    case project
    case concept
    case organization
    case document
    case decision
    case event
}

// MARK: - Conflict Flag

/// Represents metadata contradictions detected during deduplication
public struct ConflictFlag: Codable, Sendable {
    public let field: String // e.g., "role", "department"
    public let values: [String] // Contradicting values found
    public let detectedAt: Int // Timestamp
    public let resolved: Bool // Has user resolved this?

    public init(field: String, values: [String], detectedAt: Int = Int(Date().timeIntervalSince1970), resolved: Bool = false) {
        self.field = field
        self.values = values
        self.detectedAt = detectedAt
        self.resolved = resolved
    }
}

// MARK: - Entity Model

/// Canonical entity in the knowledge graph with alias resolution
public struct Entity: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var canonicalName: String
    public var aliases: [String] // Alternative names
    public var category: EntityCategory
    public var attributes: [String: String] // JSON-friendly attributes dict
    public var embedding: Data? // Vector embedding from NLEmbedding
    public var conflictFlags: [ConflictFlag]? // Metadata contradictions
    public var firstSeen: Int // Unix timestamp
    public var lastSeen: Int // Unix timestamp
    public var referenceCount: Int // How many memories reference this entity
    public var confidence: Double // 0-1, entity resolution confidence
    public var tier: String // "hot" or "cold"
    public var createdAt: Int
    public var updatedAt: Int
    public var verifiedAt: Int? // When user last verified this entity

    public init(
        id: String = UUID().uuidString,
        canonicalName: String,
        aliases: [String] = [],
        category: EntityCategory,
        attributes: [String: String] = [:],
        embedding: Data? = nil,
        conflictFlags: [ConflictFlag]? = nil,
        firstSeen: Int = Int(Date().timeIntervalSince1970),
        lastSeen: Int = Int(Date().timeIntervalSince1970),
        referenceCount: Int = 0,
        confidence: Double = 1.0,
        tier: String = "hot",
        createdAt: Int = Int(Date().timeIntervalSince1970),
        updatedAt: Int = Int(Date().timeIntervalSince1970),
        verifiedAt: Int? = nil
    ) {
        self.id = id
        self.canonicalName = canonicalName
        self.aliases = aliases
        self.category = category
        self.attributes = attributes
        self.embedding = embedding
        self.conflictFlags = conflictFlags
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.referenceCount = referenceCount
        self.confidence = confidence
        self.tier = tier
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.verifiedAt = verifiedAt
    }

    // MARK: - GRDB Codable Conversion

    enum CodingKeys: String, CodingKey {
        case id
        case canonicalName
        case aliases
        case category
        case attributes
        case embedding
        case conflictFlags
        case firstSeen
        case lastSeen
        case referenceCount
        case confidence
        case tier
        case createdAt
        case updatedAt
        case verifiedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        canonicalName = try container.decode(String.self, forKey: .canonicalName)
        aliases = (try? container.decode([String].self, forKey: .aliases)) ?? []
        category = try container.decode(EntityCategory.self, forKey: .category)
        attributes = (try? container.decode([String: String].self, forKey: .attributes)) ?? [:]
        embedding = try? container.decode(Data.self, forKey: .embedding)
        conflictFlags = try? container.decode([ConflictFlag].self, forKey: .conflictFlags)
        firstSeen = try container.decode(Int.self, forKey: .firstSeen)
        lastSeen = try container.decode(Int.self, forKey: .lastSeen)
        referenceCount = try container.decode(Int.self, forKey: .referenceCount)
        confidence = try container.decode(Double.self, forKey: .confidence)
        tier = try container.decode(String.self, forKey: .tier)
        createdAt = try container.decode(Int.self, forKey: .createdAt)
        updatedAt = try container.decode(Int.self, forKey: .updatedAt)
        verifiedAt = try? container.decode(Int.self, forKey: .verifiedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(canonicalName, forKey: .canonicalName)
        try container.encode(aliases, forKey: .aliases)
        try container.encode(category, forKey: .category)
        try container.encode(attributes, forKey: .attributes)
        try container.encode(embedding, forKey: .embedding)
        try container.encode(conflictFlags, forKey: .conflictFlags)
        try container.encode(firstSeen, forKey: .firstSeen)
        try container.encode(lastSeen, forKey: .lastSeen)
        try container.encode(referenceCount, forKey: .referenceCount)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(tier, forKey: .tier)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(verifiedAt, forKey: .verifiedAt)
    }

    // MARK: - Computed Properties

    /// Whether this entity has been verified by the user
    public var isVerified: Bool {
        return verifiedAt != nil
    }

    /// All names (canonical + aliases) for matching
    public var allNames: [String] {
        return [canonicalName] + aliases
    }

    /// Whether this entity is in hot tier (high-confidence, frequently used)
    public var isHotTier: Bool {
        return tier == "hot"
    }
}
