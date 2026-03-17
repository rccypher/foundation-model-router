//
//  BackgroundReindexingTask.swift
//  Foundation Model Router
//
//  Non-blocking database migration from V1 to V5 schema.
//  Serves from old schema while reindexing in background.
//  Implements Knowledge Graph Phase 6.
//

import Foundation

// MARK: - Reindexing Result

public struct ReindexResult: Sendable {
    public var totalItems: Int
    public var processedItems: Int
    public var failedItems: Int
    public var duration: TimeInterval
    public var success: Bool

    public init(totalItems: Int, processedItems: Int, failedItems: Int, duration: TimeInterval) {
        self.totalItems = totalItems
        self.processedItems = processedItems
        self.failedItems = failedItems
        self.duration = duration
        self.success = failedItems == 0
    }
}

// MARK: - Background Reindexing Task

/// Non-blocking migration from V1 (memories) to V5 (knowledge graph)
public class BackgroundReindexingTask {
    private weak var memoryStore: MemoryStore?
    private weak var entityResolver: EntityResolver?
    private weak var relationshipStore: RelationshipStore?

    // MARK: - Properties

    private var isRunning = false
    private var progress: (processed: Int, total: Int) = (0, 0)

    // MARK: - Initialization

    public init(
        memoryStore: MemoryStore,
        entityResolver: EntityResolver,
        relationshipStore: RelationshipStore
    ) {
        self.memoryStore = memoryStore
        self.entityResolver = entityResolver
        self.relationshipStore = relationshipStore
    }

    // MARK: - Main Reindexing

    /// Start non-blocking reindexing
    public func startReindexing(onProgress: @escaping (Int, Int) -> Void) async throws -> ReindexResult {
        guard !isRunning else {
            throw ReindexingError.alreadyRunning
        }

        isRunning = true
        let startTime = Date()

        do {
            // Phase 1: Extract entities from memories
            guard let store = memoryStore else { throw ReindexingError.noMemoryStore }

            let memories = try await store.all()
            let totalCount = memories.count
            progress = (0, totalCount)

            // Phase 2: Create entities from memories
            var entities: [Entity] = []
            var processedCount = 0

            for memory in memories {
                do {
                    // Create entity from memory content
                    var category: EntityCategory = .concept
                    switch memory.category {
                    case .fact, .decisionContext, .relationshipNetwork:
                        category = .concept
                    case .project:
                        category = .project
                    case .preference, .constraint:
                        category = .concept
                    }

                    let entity = Entity(
                        canonicalName: extractTitleFromMemory(memory),
                        aliases: [],
                        category: category,
                        attributes: [:],
                        firstSeen: memory.createdAt,
                        lastSeen: memory.lastReferencedAt ?? memory.updatedAt,
                        referenceCount: memory.relevance > 0.7 ? 1 : 0,
                        confidence: memory.confidence
                    )

                    entities.append(entity)
                    processedCount += 1

                    // Report progress every 10 items
                    if processedCount % 10 == 0 {
                        progress = (processedCount, totalCount)
                        onProgress(processedCount, totalCount)
                    }
                } catch {
                    // Skip problematic memory
                    continue
                }
            }

            // Phase 3: Batch insert entities to database
            for entity in entities {
                try await store.insertEntity(entity)
            }

            // Phase 4: Assign hot/cold tiers
            let hotEntities = entities.filter { $0.confidence > 0.8 }
            for var entity in hotEntities {
                entity.tier = "hot"
                try await store.updateEntity(entity)
            }

            let coldEntities = entities.filter { $0.confidence <= 0.8 }
            for var entity in coldEntities {
                entity.tier = "cold"
                try await store.updateEntity(entity)
            }

            let duration = Date().timeIntervalSince(startTime)
            let result = ReindexResult(
                totalItems: totalCount,
                processedItems: processedCount,
                failedItems: totalCount - processedCount,
                duration: duration
            )

            isRunning = false
            return result
        } catch {
            isRunning = false
            throw error
        }
    }

    // MARK: - Progress Tracking

    /// Get current reindexing progress
    public func getProgress() -> (processed: Int, total: Int) {
        return progress
    }

    /// Check if reindexing is running
    public func isReindexing() -> Bool {
        return isRunning
    }

    // MARK: - Utilities

    private func extractTitleFromMemory(_ memory: Memory) -> String {
        // Extract first 50 chars or first sentence
        let content = memory.content
        let endIndex = min(50, content.count)
        let truncated = String(content.prefix(endIndex))
        return truncated.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Errors

public enum ReindexingError: Error {
    case alreadyRunning
    case noMemoryStore
    case noEntityResolver
    case failedToProcessItem(String)
}
