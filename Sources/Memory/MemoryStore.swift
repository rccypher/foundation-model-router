//
//  MemoryStore.swift
//  Foundation Model Router
//
//  GRDB + SQLCipher encrypted database for memory storage.
//  Implements FR-210, FR-212, FR-213.
//

import Foundation
import GRDB
import Models

// MARK: - Memory Model

/// Core memory record stored in the database
public struct Memory: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var category: MemoryCategory
    public var content: String
    public var confidence: Double // 0-1
    public var relevance: Double  // 0-1
    public var source: String     // "query" or "response"
    public var sourceTurnId: String?
    public var createdAt: Int     // Unix timestamp
    public var updatedAt: Int
    public var lastReferencedAt: Int?

    public init(
        id: String = UUID().uuidString,
        category: MemoryCategory,
        content: String,
        confidence: Double,
        relevance: Double,
        source: String,
        sourceTurnId: String? = nil,
        createdAt: Int = Int(Date().timeIntervalSince1970),
        updatedAt: Int = Int(Date().timeIntervalSince1970),
        lastReferencedAt: Int? = nil
    ) {
        self.id = id
        self.category = category
        self.content = content
        self.confidence = confidence
        self.relevance = relevance
        self.source = source
        self.sourceTurnId = sourceTurnId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastReferencedAt = lastReferencedAt
    }
}

/// Memory categories (FR-201-205)
public enum MemoryCategory: String, Codable, Sendable {
    case fact
    case decisionContext = "decision_context"
    case relationshipNetwork = "relationship_network"
    case project
    case preference
    case constraint
}

// MARK: - Memory Embedding

/// Vector embedding for semantic search
public struct MemoryEmbedding: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var memoryId: String
    public var embedding: Data    // Serialized [Float] array
    public var embeddingModel: String
    public var createdAt: Int

    public init(
        memoryId: String,
        embedding: Data,
        embeddingModel: String,
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.memoryId = memoryId
        self.embedding = embedding
        self.embeddingModel = embeddingModel
        self.createdAt = createdAt
    }

    /// Convert float array to Data
    public static func encodeEmbedding(_ vector: [Float]) -> Data {
        return Data(bytes: vector, count: vector.count * MemoryLayout<Float>.size)
    }

    /// Convert Data back to float array
    public func decodeEmbedding() -> [Float]? {
        let count = embedding.count / MemoryLayout<Float>.size
        var array = [Float](repeating: 0, count: count)
        embedding.withUnsafeBytes { ptr in
            array.withUnsafeMutableBytes { destPtr in
                destPtr.copyMemory(from: UnsafeRawBufferPointer(start: ptr.baseAddress, count: embedding.count))
            }
        }
        return array
    }
}

// MARK: - Memory Relation

/// Relationship between two memories
public struct MemoryRelation: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var memoryIdA: String
    public var memoryIdB: String
    public var relationType: String // "related_to", "contradicts", "supports", "prerequisite_for"
    public var strength: Double // 0-1
    public var createdAt: Int

    public init(
        id: String = UUID().uuidString,
        memoryIdA: String,
        memoryIdB: String,
        relationType: String,
        strength: Double,
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.memoryIdA = memoryIdA
        self.memoryIdB = memoryIdB
        self.relationType = relationType
        self.strength = strength
        self.createdAt = createdAt
    }
}

// MARK: - Session Types

/// Chat session record
public struct Session: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var createdAt: Int
    public var endedAt: Int?
    public var endedReason: String? // "timeout", "explicit_clear", "app_terminated"
    public var turnCount: Int
    public var summary: String?

    public init(
        id: String = UUID().uuidString,
        createdAt: Int = Int(Date().timeIntervalSince1970),
        endedAt: Int? = nil,
        endedReason: String? = nil,
        turnCount: Int = 0,
        summary: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.endedAt = endedAt
        self.endedReason = endedReason
        self.turnCount = turnCount
        self.summary = summary
    }
}

/// Individual turn within a session
public struct SessionTurn: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var sessionId: String
    public var turnIndex: Int
    public var role: String // "user" or "assistant"
    public var content: String
    public var modelUsed: String?
    public var memoryIdsReferenced: String? // JSON array
    public var tokenCount: Int?
    public var createdAt: Int

    public init(
        id: String = UUID().uuidString,
        sessionId: String,
        turnIndex: Int,
        role: String,
        content: String,
        modelUsed: String? = nil,
        memoryIdsReferenced: String? = nil,
        tokenCount: Int? = nil,
        createdAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.sessionId = sessionId
        self.turnIndex = turnIndex
        self.role = role
        self.content = content
        self.modelUsed = modelUsed
        self.memoryIdsReferenced = memoryIdsReferenced
        self.tokenCount = tokenCount
        self.createdAt = createdAt
    }
}

// MARK: - Additional Tables

/// Offline query queue
public struct OfflineQueueItem: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var queryText: String
    public var tierOverride: Int?
    public var createdAt: Int
    public var dispatchedAt: Int?
    public var dispatchError: String?
    public var dispatchResponseId: String?

    public init(
        id: String = UUID().uuidString,
        queryText: String,
        tierOverride: Int? = nil,
        createdAt: Int = Int(Date().timeIntervalSince1970),
        dispatchedAt: Int? = nil,
        dispatchError: String? = nil,
        dispatchResponseId: String? = nil
    ) {
        self.id = id
        self.queryText = queryText
        self.tierOverride = tierOverride
        self.createdAt = createdAt
        self.dispatchedAt = dispatchedAt
        self.dispatchError = dispatchError
        self.dispatchResponseId = dispatchResponseId
    }
}

/// Discard log for Smart Archive
public struct DiscardLogEntry: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var emailMessageId: String?
    public var subject: String?
    public var sender: String?
    public var classifiedDate: Int
    public var classifierConfidence: Double
    public var discardedAt: Int
    public var restoredAt: Int?
    public var restorationReason: String?

    public init(
        id: String = UUID().uuidString,
        emailMessageId: String? = nil,
        subject: String? = nil,
        sender: String? = nil,
        classifiedDate: Int = Int(Date().timeIntervalSince1970),
        classifierConfidence: Double,
        discardedAt: Int = Int(Date().timeIntervalSince1970),
        restoredAt: Int? = nil,
        restorationReason: String? = nil
    ) {
        self.id = id
        self.emailMessageId = emailMessageId
        self.subject = subject
        self.sender = sender
        self.classifiedDate = classifiedDate
        self.classifierConfidence = classifierConfidence
        self.discardedAt = discardedAt
        self.restoredAt = restoredAt
        self.restorationReason = restorationReason
    }
}

/// Debug log entry
public struct DebugLog: Codable, FetchableRecord, PersistableRecord, Sendable {
    public var id: String
    public var component: String
    public var function: String
    public var level: String // error, warning, info, debug
    public var message: String
    public var timestamp: Int
    public var metadata: String? // JSON

    public init(
        id: String = UUID().uuidString,
        component: String,
        function: String,
        level: String,
        message: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        metadata: String? = nil
    ) {
        self.id = id
        self.component = component
        self.function = function
        self.level = level
        self.message = message
        self.timestamp = timestamp
        self.metadata = metadata
    }
}

// MARK: - Memory Store Actor

/// Thread-safe encrypted database for memory storage (FR-210, FR-212, FR-213)
public actor MemoryStore {

    // MARK: - Constants

    private static let keychainKey = "FoundationModelRouter.MemoryDBPassword"
    private static let dbFilename = "memories.db"

    // MARK: - Properties

    private var dbPool: DatabasePool?
    private let dbPath: String

    // MARK: - Initialization

    public init() throws {
        // Create database directory
        let supportDir = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let appDir = supportDir.appendingPathComponent("FoundationModelRouter", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)

        self.dbPath = appDir.appendingPathComponent(Self.dbFilename).path
    }

    // MARK: - Lazy Database Initialization

    /// Open database with SQLCipher encryption (lazy initialization)
    private func getDatabase() throws -> DatabasePool {
        if let pool = dbPool {
            return pool
        }

        // Get or create encryption password
        let password = try getOrCreatePassword()

        // Configure SQLCipher
        var config = Configuration()
        config.prepareDatabase { db in
            // Set SQLCipher passphrase using PRAGMA key
            try db.execute(sql: "PRAGMA key = '\(password)'")
            // Set SQLCipher version compatibility
            try db.execute(sql: "PRAGMA cipher_compatibility = 4")
        }

        // Create database pool (allows concurrent reads)
        let pool = try DatabasePool(path: dbPath, configuration: config)

        // Create schema if needed
        try pool.write { db in
            try createSchema(db)
        }

        self.dbPool = pool
        return pool
    }

    /// Get existing password or create new one
    private func getOrCreatePassword() throws -> String {
        if let existing = try? Keychain.retrieve(key: Self.keychainKey) {
            return existing
        }

        // Generate new password
        let newPassword = Keychain.generateRandomPassword(length: 32)
        try Keychain.store(key: Self.keychainKey, value: newPassword)
        return newPassword
    }

    // MARK: - Schema Creation

    private func createSchema(_ db: Database) throws {
        // Memories table
        try db.create(table: "memories", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("category", .text).notNull()
            t.column("content", .text).notNull()
            t.column("confidence", .double)
            t.column("relevance", .double)
            t.column("source", .text)
            t.column("sourceTurnId", .text)
            t.column("createdAt", .integer)
            t.column("updatedAt", .integer)
            t.column("lastReferencedAt", .integer)
        }

        // Indexes for memories
        try db.create(index: "idx_memories_category_relevance",
                      on: "memories",
                      columns: ["category", "relevance"],
                      ifNotExists: true)

        // Memory embeddings table
        try db.create(table: "memoryEmbeddings", ifNotExists: true) { t in
            t.column("memoryId", .text).primaryKey()
            t.column("embedding", .blob)
            t.column("embeddingModel", .text)
            t.column("createdAt", .integer)
            t.foreignKey(["memoryId"], references: "memories", columns: ["id"], onDelete: .cascade)
        }

        // Memory relations table
        try db.create(table: "memoryRelations", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("memoryIdA", .text).notNull()
            t.column("memoryIdB", .text).notNull()
            t.column("relationType", .text)
            t.column("strength", .double)
            t.column("createdAt", .integer)
            t.foreignKey(["memoryIdA"], references: "memories", columns: ["id"], onDelete: .cascade)
            t.foreignKey(["memoryIdB"], references: "memories", columns: ["id"], onDelete: .cascade)
        }

        // Sessions table
        try db.create(table: "sessions", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("createdAt", .integer)
            t.column("endedAt", .integer)
            t.column("endedReason", .text)
            t.column("turnCount", .integer)
            t.column("summary", .text)
        }

        // Session turns table
        try db.create(table: "sessionTurns", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("sessionId", .text).notNull()
            t.column("turnIndex", .integer)
            t.column("role", .text)
            t.column("content", .text)
            t.column("modelUsed", .text)
            t.column("memoryIdsReferenced", .text)
            t.column("tokenCount", .integer)
            t.column("createdAt", .integer)
            t.foreignKey(["sessionId"], references: "sessions", columns: ["id"], onDelete: .cascade)
        }

        // Index for session turns
        try db.create(index: "idx_session_turns",
                      on: "sessionTurns",
                      columns: ["sessionId", "turnIndex"],
                      ifNotExists: true)

        // Offline queue table
        try db.create(table: "offlineQueue", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("queryText", .text)
            t.column("tierOverride", .integer)
            t.column("createdAt", .integer)
            t.column("dispatchedAt", .integer)
            t.column("dispatchError", .text)
            t.column("dispatchResponseId", .text)
        }

        // Discard log table
        try db.create(table: "discardLog", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("emailMessageId", .text)
            t.column("subject", .text)
            t.column("sender", .text)
            t.column("classifiedDate", .integer)
            t.column("classifierConfidence", .double)
            t.column("discardedAt", .integer)
            t.column("restoredAt", .integer)
            t.column("restorationReason", .text)
        }

        // Debug logs table
        try db.create(table: "debugLogs", ifNotExists: true) { t in
            t.column("id", .text).primaryKey()
            t.column("component", .text)
            t.column("function", .text)
            t.column("level", .text)
            t.column("message", .text)
            t.column("timestamp", .integer)
            t.column("metadata", .text)
        }

        // FTS5 table for full-text search on memories
        try db.create(virtualTable: "memories_fts", ifNotExists: true, using: FTS5()) { t in
            t.column("content")
        }
    }

    // MARK: - CRUD Operations (Memories)

    /// Insert a new memory
    public func insert(_ memory: Memory) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try memory.insert(db)

            // Update FTS index
            try db.execute(
                sql: "INSERT INTO memories_fts(rowid, content) VALUES (?, ?)",
                arguments: [memory.id.hashValue, memory.content]
            )
        }
    }

    /// Update an existing memory
    public func update(_ memory: Memory) async throws {
        let db = try getDatabase()
        var updated = memory
        updated.updatedAt = Int(Date().timeIntervalSince1970)

        // Make a copy for closure capture (Sendable safety)
        let finalMemory = updated

        try await db.write { db in
            try finalMemory.update(db)

            // Update FTS index
            try db.execute(
                sql: "UPDATE memories_fts SET content = ? WHERE rowid = ?",
                arguments: [finalMemory.content, finalMemory.id.hashValue]
            )
        }
    }

    /// Delete a memory by ID
    public func delete(id: String) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try db.execute(sql: "DELETE FROM memories WHERE id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM memories_fts WHERE rowid = ?", arguments: [id.hashValue])
        }
    }

    /// Get a memory by ID
    public func get(id: String) async throws -> Memory? {
        let db = try getDatabase()
        return try await db.read { db in
            try Memory.fetchOne(db, sql: "SELECT * FROM memories WHERE id = ?", arguments: [id])
        }
    }

    /// Query memories by category
    public func queryByCategory(_ category: MemoryCategory) async throws -> [Memory] {
        let db = try getDatabase()
        return try await db.read { db in
            try Memory.fetchAll(db, sql: "SELECT * FROM memories WHERE category = ? ORDER BY relevance DESC", arguments: [category.rawValue])
        }
    }

    /// Search memories using full-text search
    public func searchFreetext(_ query: String) async throws -> [Memory] {
        let db = try getDatabase()
        return try await db.read { db in
            let sql = """
                SELECT m.* FROM memories m
                JOIN memories_fts fts ON fts.rowid = ABS(m.id)
                WHERE memories_fts MATCH ?
                ORDER BY rank
                LIMIT 50
                """
            return try Memory.fetchAll(db, sql: sql, arguments: [query])
        }
    }

    /// Get all memories
    public func all() async throws -> [Memory] {
        let db = try getDatabase()
        return try await db.read { db in
            try Memory.fetchAll(db)
        }
    }

    /// Count total memories
    public func count() async throws -> Int {
        let db = try getDatabase()
        return try await db.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM memories") ?? 0
        }
    }

    /// Delete memories older than specified days
    public func deleteOlderThan(days: Int) async throws {
        let db = try getDatabase()
        let cutoffTimestamp = Int(Date().timeIntervalSince1970) - (days * 24 * 60 * 60)

        try await db.write { db in
            try db.execute(sql: "DELETE FROM memories WHERE createdAt < ?", arguments: [cutoffTimestamp])
        }
    }

    // MARK: - Embedding Operations

    /// Store embedding for a memory
    public func storeEmbedding(_ embedding: MemoryEmbedding) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try embedding.insert(db)
        }
    }

    /// Get embedding for a memory
    public func getEmbedding(memoryId: String) async throws -> MemoryEmbedding? {
        let db = try getDatabase()
        return try await db.read { db in
            try MemoryEmbedding.fetchOne(db, sql: "SELECT * FROM memoryEmbeddings WHERE memoryId = ?", arguments: [memoryId])
        }
    }

    /// Get all embeddings
    public func allEmbeddings() async throws -> [MemoryEmbedding] {
        let db = try getDatabase()
        return try await db.read { db in
            try MemoryEmbedding.fetchAll(db)
        }
    }

    // MARK: - Session Operations

    /// Insert a new session
    public func insertSession(_ session: Session) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try session.insert(db)
        }
    }

    /// Update a session
    public func updateSession(_ session: Session) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try session.update(db)
        }
    }

    /// Get session by ID
    public func getSession(id: String) async throws -> Session? {
        let db = try getDatabase()
        return try await db.read { db in
            try Session.fetchOne(db, sql: "SELECT * FROM sessions WHERE id = ?", arguments: [id])
        }
    }

    /// Insert a session turn
    public func insertSessionTurn(_ turn: SessionTurn) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try turn.insert(db)
        }
    }

    /// Get all turns for a session
    public func getSessionTurns(sessionId: String) async throws -> [SessionTurn] {
        let db = try getDatabase()
        return try await db.read { db in
            try SessionTurn.fetchAll(db, sql: "SELECT * FROM sessionTurns WHERE sessionId = ? ORDER BY turnIndex", arguments: [sessionId])
        }
    }

    // MARK: - Debug Logging

    /// Insert a debug log entry
    public func insertDebugLog(_ log: DebugLog) async throws {
        let db = try getDatabase()
        try await db.write { db in
            try log.insert(db)
        }
    }

    /// Get recent debug logs
    public func getRecentDebugLogs(limit: Int = 100) async throws -> [DebugLog] {
        let db = try getDatabase()
        return try await db.read { db in
            try DebugLog.fetchAll(db, sql: "SELECT * FROM debugLogs ORDER BY timestamp DESC LIMIT ?", arguments: [limit])
        }
    }

    /// Delete debug logs older than specified days
    public func pruneDebugLogs(olderThanDays: Int) async throws {
        let db = try getDatabase()
        let cutoffTimestamp = Int(Date().timeIntervalSince1970) - (olderThanDays * 24 * 60 * 60)

        try await db.write { db in
            try db.execute(sql: "DELETE FROM debugLogs WHERE timestamp < ?", arguments: [cutoffTimestamp])
        }
    }
}
