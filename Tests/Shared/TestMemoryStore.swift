//
//  TestMemoryStore.swift
//  Foundation Model Router Tests
//
//  In-memory test implementation of MemoryStore for fast, isolated testing
//

import Foundation
import GRDB
@testable import Memory
@testable import Models

/// In-memory SQLite database for testing memory operations
/// No encryption, fast initialization, automatic cleanup
public final class TestMemoryStore: Sendable {
    private let dbQueue: DatabaseQueue

    public init() throws {
        // Create in-memory database
        dbQueue = try DatabaseQueue()

        // Initialize schema
        try initializeSchema()
    }

    // MARK: - Schema Initialization

    private func initializeSchema() throws {
        try dbQueue.write { db in
            // Memories table
            try db.create(table: "memories", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("category", .text).notNull()
                t.column("subject", .text).notNull()
                t.column("predicate", .text).notNull()
                t.column("object", .text).notNull()
                t.column("confidence", .double).notNull()
                t.column("relevance", .double).notNull()
                t.column("created_at", .datetime).notNull()
                t.column("updated_at", .datetime).notNull()
                t.column("source_type", .text).notNull()
                t.column("source_id", .text)
            }

            // Indexes for performance
            try db.create(index: "idx_memories_category", on: "memories", columns: ["category"])
            try db.create(index: "idx_memories_confidence", on: "memories", columns: ["confidence"])
            try db.create(index: "idx_memories_created_at", on: "memories", columns: ["created_at"])

            // Embeddings table
            try db.create(table: "embeddings", ifNotExists: true) { t in
                t.column("memory_id", .text).primaryKey()
                t.column("vector", .blob).notNull()
                t.column("model", .text).notNull()
            }

            // Sessions table
            try db.create(table: "sessions", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("created_at", .datetime).notNull()
                t.column("updated_at", .datetime).notNull()
                t.column("turn_count", .integer).notNull()
                t.column("token_count", .integer).notNull()
            }

            // Session turns table
            try db.create(table: "session_turns", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("session_id", .text).notNull().references("sessions", onDelete: .cascade)
                t.column("turn_index", .integer).notNull()
                t.column("role", .text).notNull()
                t.column("content", .text).notNull()
                t.column("tier", .integer).notNull()
                t.column("created_at", .datetime).notNull()
            }

            // Offline queue table
            try db.create(table: "offline_queue", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("query", .text).notNull()
                t.column("tier", .integer).notNull()
                t.column("created_at", .datetime).notNull()
                t.column("retry_count", .integer).notNull()
            }

            // Email metadata table
            try db.create(table: "emails", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("subject", .text).notNull()
                t.column("from_address", .text).notNull()
                t.column("received_at", .datetime).notNull()
                t.column("classification", .text).notNull()
                t.column("categories", .text).notNull() // JSON array
                t.column("synced_at", .datetime).notNull()
            }
        }
    }

    // MARK: - Test Data Population

    /// Populate with sample memories for testing
    public func populateWithSampleData() throws {
        try dbQueue.write { db in
            let sampleMemories = MemoryTestFixtures.sampleMemories()
            for memory in sampleMemories {
                try insertMemory(memory, in: db)
            }
        }
    }

    private func insertMemory(_ memory: TestMemory, in db: Database) throws {
        try db.execute(
            sql: """
                INSERT INTO memories (id, category, subject, predicate, object, confidence, relevance, created_at, updated_at, source_type, source_id)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                memory.id,
                memory.category,
                memory.subject,
                memory.predicate,
                memory.object,
                memory.confidence,
                memory.relevance,
                memory.createdAt,
                memory.updatedAt,
                memory.sourceType,
                memory.sourceId
            ]
        )
    }

    // MARK: - CRUD Operations

    public func insertMemory(
        id: String,
        category: String,
        subject: String,
        predicate: String,
        object: String,
        confidence: Double,
        relevance: Double,
        sourceType: String,
        sourceId: String?
    ) throws {
        try dbQueue.write { db in
            let now = Date()
            try db.execute(
                sql: """
                    INSERT INTO memories (id, category, subject, predicate, object, confidence, relevance, created_at, updated_at, source_type, source_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [id, category, subject, predicate, object, confidence, relevance, now, now, sourceType, sourceId]
            )
        }
    }

    public func getMemory(id: String) throws -> TestMemory? {
        try dbQueue.read { db in
            try TestMemory.fetchOne(db, sql: "SELECT * FROM memories WHERE id = ?", arguments: [id])
        }
    }

    public func queryMemories(category: String? = nil, limit: Int = 10) throws -> [TestMemory] {
        try dbQueue.read { db in
            var sql = "SELECT * FROM memories"
            var arguments: [DatabaseValueConvertible] = []

            if let category = category {
                sql += " WHERE category = ?"
                arguments.append(category)
            }

            sql += " ORDER BY confidence DESC, created_at DESC LIMIT ?"
            arguments.append(limit)

            return try TestMemory.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))
        }
    }

    public func deleteMemory(id: String) throws {
        try dbQueue.write { db in
            try db.execute(sql: "DELETE FROM memories WHERE id = ?", arguments: [id])
        }
    }

    public func updateMemory(id: String, confidence: Double? = nil, relevance: Double? = nil) throws {
        try dbQueue.write { db in
            var updates: [String] = []
            var arguments: [DatabaseValueConvertible] = []

            if let confidence = confidence {
                updates.append("confidence = ?")
                arguments.append(confidence)
            }
            if let relevance = relevance {
                updates.append("relevance = ?")
                arguments.append(relevance)
            }

            if !updates.isEmpty {
                updates.append("updated_at = ?")
                arguments.append(Date())
                arguments.append(id)

                let sql = "UPDATE memories SET \(updates.joined(separator: ", ")) WHERE id = ?"
                try db.execute(sql: sql, arguments: StatementArguments(arguments))
            }
        }
    }

    // MARK: - Query Performance

    public func countMemories() throws -> Int {
        try dbQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM memories") ?? 0
        }
    }

    // MARK: - Cleanup

    public func clearAllData() throws {
        try dbQueue.write { db in
            try db.execute(sql: "DELETE FROM session_turns")
            try db.execute(sql: "DELETE FROM sessions")
            try db.execute(sql: "DELETE FROM embeddings")
            try db.execute(sql: "DELETE FROM memories")
            try db.execute(sql: "DELETE FROM offline_queue")
            try db.execute(sql: "DELETE FROM emails")
        }
    }
}

// MARK: - Test Memory Model

public struct TestMemory: Decodable, FetchableRecord, Sendable {
    public let id: String
    public let category: String
    public let subject: String
    public let predicate: String
    public let object: String
    public let confidence: Double
    public let relevance: Double
    public let createdAt: Date
    public let updatedAt: Date
    public let sourceType: String
    public let sourceId: String?

    enum CodingKeys: String, CodingKey {
        case id, category, subject, predicate, object, confidence, relevance
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case sourceType = "source_type"
        case sourceId = "source_id"
    }
}

// MARK: - Test Fixtures

public struct MemoryTestFixtures {
    /// Sample memories for testing
    public static func sampleMemories() -> [TestMemory] {
        let now = Date()
        let yesterday = now.addingTimeInterval(-86400)
        let lastWeek = now.addingTimeInterval(-7 * 86400)

        return [
            TestMemory(
                id: "mem_001",
                category: "fact",
                subject: "user",
                predicate: "prefers",
                object: "Swift over Objective-C",
                confidence: 0.95,
                relevance: 0.9,
                createdAt: lastWeek,
                updatedAt: lastWeek,
                sourceType: "conversation",
                sourceId: "sess_123"
            ),
            TestMemory(
                id: "mem_002",
                category: "project",
                subject: "Foundation Model Router",
                predicate: "uses",
                object: "GRDB for persistence",
                confidence: 0.99,
                relevance: 0.95,
                createdAt: yesterday,
                updatedAt: yesterday,
                sourceType: "conversation",
                sourceId: "sess_456"
            ),
            TestMemory(
                id: "mem_003",
                category: "preference",
                subject: "user",
                predicate: "likes",
                object: "detailed technical explanations",
                confidence: 0.85,
                relevance: 0.8,
                createdAt: lastWeek,
                updatedAt: lastWeek,
                sourceType: "email",
                sourceId: "email_789"
            ),
            TestMemory(
                id: "mem_004",
                category: "decision",
                subject: "team",
                predicate: "decided",
                object: "macOS 14+ deployment target",
                confidence: 0.9,
                relevance: 0.85,
                createdAt: yesterday,
                updatedAt: yesterday,
                sourceType: "conversation",
                sourceId: "sess_456"
            ),
            TestMemory(
                id: "mem_005",
                category: "relationship",
                subject: "MemoryStore",
                predicate: "depends_on",
                object: "GRDB.swift",
                confidence: 0.98,
                relevance: 0.9,
                createdAt: now,
                updatedAt: now,
                sourceType: "code_analysis",
                sourceId: nil
            )
        ]
    }

    /// Sample session turns for testing
    public static func sampleSessionTurns() -> [(role: String, content: String, tier: Int)] {
        return [
            (role: "user", content: "What is the capital of France?", tier: 2),
            (role: "assistant", content: "The capital of France is Paris.", tier: 2),
            (role: "user", content: "Tell me more about its history.", tier: 3),
            (role: "assistant", content: "Paris has a rich history dating back to ancient times...", tier: 3)
        ]
    }
}
