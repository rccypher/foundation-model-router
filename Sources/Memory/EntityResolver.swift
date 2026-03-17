//
//  EntityResolver.swift
//  Foundation Model Router
//
//  Entity resolution with hybrid Levenshtein + vector embedding matching.
//  Global Actor prevents contention with MemoryStore writes.
//  Implements Knowledge Graph Phase 1.
//

import Foundation
import GRDB
import NaturalLanguage

// MARK: - LRU Cache for Entities

private class LRUCache<Key: Hashable, Value> {
    private let maxSize: Int
    private var cache: [Key: Value] = [:]
    private var order: [Key] = [] // Track LRU order

    init(maxSize: Int = 2000) {
        self.maxSize = maxSize
    }

    func get(_ key: Key) -> Value? {
        guard let value = cache[key] else { return nil }
        // Move to end (most recently used)
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    func set(_ key: Key, _ value: Value) {
        // Remove if exists
        if cache[key] != nil {
            order.removeAll { $0 == key }
        }

        // Add to end
        cache[key] = value
        order.append(key)

        // Evict oldest if over capacity
        if cache.count > maxSize {
            if let oldest = order.first {
                cache.removeValue(forKey: oldest)
                order.removeFirst()
            }
        }
    }

    func clear() {
        cache.removeAll()
        order.removeAll()
    }
}

// MARK: - Global Actor for Entity Resolution

/// Global actor that prevents UI thread blocking and contention with MemoryStore
@globalActor
public actor EntityResolver {
    public static let shared = EntityResolver()

    // MARK: - Properties

    private weak var memoryStore: MemoryStore?
    private weak var vectorManager: VectorIndexManager?
    private let cache: LRUCache<String, Entity> = LRUCache(maxSize: 2000)
    private var entities: [String: Entity] = [:] // id -> Entity
    private var nameIndex: [String: String] = [:] // canonicalName -> id

    // MARK: - Constants

    private static let LEVENSHTEIN_THRESHOLD = 2
    private static let EMBEDDING_SIMILARITY_THRESHOLD = 0.90
    private static let NAME_SIMILARITY_THRESHOLD = 0.85

    // MARK: - Initialization

    public init() {}

    /// Inject dependencies after creation
    public func initialize(memoryStore: MemoryStore, vectorManager: VectorIndexManager) {
        self.memoryStore = memoryStore
        self.vectorManager = vectorManager
    }

    // MARK: - Entity Resolution

    /// Resolve or create an entity with hybrid matching
    /// - Parameters:
    ///   - name: Entity name to resolve
    ///   - category: Entity category
    ///   - context: Optional context for disambiguation
    /// - Returns: Canonical Entity (new or existing)
    public func resolveEntity(
        name: String,
        category: EntityCategory,
        context: String? = nil
    ) async -> Entity {
        let normalizedName = name.trimmingCharacters(in: .whitespaces)

        // Check cache first
        let cacheKey = "\(category.rawValue):\(normalizedName.lowercased())"
        if let cached = cache.get(cacheKey) {
            return cached
        }

        // Try exact match in index
        let indexKey = normalizedName.lowercased()
        if let existingId = nameIndex[indexKey],
           let existing = entities[existingId],
           existing.category == category {
            cache.set(cacheKey, existing)
            return existing
        }

        // Try Levenshtein distance matching
        if let matched = try? await findByLevenshteinDistance(
            name: normalizedName,
            category: category
        ) {
            cache.set(cacheKey, matched)
            return matched
        }

        // Try embedding similarity matching
        if let matched = try? await findByEmbeddingSimilarity(
            name: normalizedName,
            category: category
        ) {
            cache.set(cacheKey, matched)
            return matched
        }

        // Create new entity
        let newEntity = Entity(
            canonicalName: normalizedName,
            aliases: [],
            category: category,
            embedding: try? await vectorManager?.embedString(normalizedName),
            confidence: 1.0
        )

        // Store and index
        entities[newEntity.id] = newEntity
        nameIndex[indexKey] = newEntity.id
        cache.set(cacheKey, newEntity)

        // Persist to database
        if let store = memoryStore {
            try? await store.insertEntity(newEntity)
        }

        return newEntity
    }

    /// Find entity by Levenshtein distance
    private func findByLevenshteinDistance(
        name: String,
        category: EntityCategory
    ) async throws -> Entity? {
        let candidates = entities.values.filter { $0.category == category }

        for entity in candidates {
            for candidateName in entity.allNames {
                let distance = levenshteinDistance(name.lowercased(), candidateName.lowercased())
                if distance <= Self.LEVENSHTEIN_THRESHOLD {
                    return entity
                }
            }
        }

        return nil
    }

    /// Find entity by embedding similarity
    private func findByEmbeddingSimilarity(
        name: String,
        category: EntityCategory
    ) async throws -> Entity? {
        guard let vectorMgr = vectorManager else { return nil }

        // Get embedding for input name as Data
        guard let queryEmbeddingData = try? await vectorMgr.embedString(name),
              let queryEmbedding = decodeEmbedding(queryEmbeddingData) else {
            return nil
        }

        let candidates = entities.values.filter { $0.category == category && $0.embedding != nil }

        var bestMatch: (entity: Entity, similarity: Double)?

        for entity in candidates {
            guard let embeddingData = entity.embedding,
                  let entityEmbedding = decodeEmbedding(embeddingData) else {
                continue
            }

            let similarity = cosineSimilarity(queryEmbedding, entityEmbedding)

            if similarity >= Self.EMBEDDING_SIMILARITY_THRESHOLD {
                if let current = bestMatch, current.similarity > similarity {
                    continue
                }
                bestMatch = (entity, similarity)
            }
        }

        return bestMatch?.entity
    }

    /// Detect metadata conflicts when merging entities
    public func detectConflicts(primary: Entity, duplicate: Entity) -> [ConflictFlag] {
        var conflicts: [ConflictFlag] = []

        // Check for attribute contradictions
        let allKeys = Set(primary.attributes.keys).union(Set(duplicate.attributes.keys))

        for key in allKeys {
            let primaryValue = primary.attributes[key]
            let duplicateValue = duplicate.attributes[key]

            if let pv = primaryValue, let dv = duplicateValue, pv != dv {
                conflicts.append(
                    ConflictFlag(
                        field: key,
                        values: [pv, dv],
                        resolved: false
                    )
                )
            }
        }

        return conflicts
    }

    /// Merge duplicate entities into primary
    public func mergeEntities(
        primary: Entity,
        duplicate: Entity,
        resolutionChoice: [String: String] = [:] // field -> chosen value
    ) async throws -> Entity {
        var merged = primary

        // Update merged entity
        merged.aliases.append(contentsOf: duplicate.aliases)
        merged.aliases.append(duplicate.canonicalName)
        merged.lastSeen = max(primary.lastSeen, duplicate.lastSeen)
        merged.referenceCount += duplicate.referenceCount
        merged.updatedAt = Int(Date().timeIntervalSince1970)

        // Merge attributes with user's conflict resolution
        for (key, value) in duplicate.attributes {
            if !merged.attributes.keys.contains(key) {
                merged.attributes[key] = value
            } else if let resolution = resolutionChoice[key] {
                merged.attributes[key] = resolution
            }
        }

        // Update indexes
        let duplicateKey = duplicate.canonicalName.lowercased()
        nameIndex.removeValue(forKey: duplicateKey)

        // Persist
        if let store = memoryStore {
            try await store.updateEntity(merged)
            try await store.deleteEntity(id: duplicate.id)
        }

        entities[merged.id] = merged
        cache.set(merged.canonicalName.lowercased(), merged)

        return merged
    }

    // MARK: - Utilities

    /// Levenshtein distance between two strings
    private func levenshteinDistance(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)
        let aLen = aChars.count
        let bLen = bChars.count

        // Initialize DP table
        var dp: [[Int]] = Array(repeating: Array(repeating: 0, count: bLen + 1), count: aLen + 1)

        for i in 0...aLen {
            dp[i][0] = i
        }
        for j in 0...bLen {
            dp[0][j] = j
        }

        for i in 1...aLen {
            for j in 1...bLen {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                dp[i][j] = min(
                    dp[i - 1][j] + 1,
                    dp[i][j - 1] + 1,
                    dp[i - 1][j - 1] + cost
                )
            }
        }

        return dp[aLen][bLen]
    }

    /// Cosine similarity between two vectors
    private func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count else { return 0.0 }

        var dotProduct: Double = 0.0
        var normA: Double = 0.0
        var normB: Double = 0.0

        for i in 0..<a.count {
            dotProduct += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }

        let magnitude = sqrt(normA) * sqrt(normB)
        guard magnitude > 0 else { return 0.0 }

        return dotProduct / magnitude
    }

    /// Decode embedding from Data to [Double]
    private func decodeEmbedding(_ data: Data) -> [Double]? {
        let count = data.count / MemoryLayout<Float>.size
        var array = [Float](repeating: 0, count: count)

        data.withUnsafeBytes { ptr in
            array.withUnsafeMutableBytes { destPtr in
                destPtr.copyMemory(from: UnsafeRawBufferPointer(start: ptr.baseAddress, count: data.count))
            }
        }

        return array.map { Double($0) }
    }

    /// Clear cache
    public func clearCache() {
        cache.clear()
    }

    /// Get entity by ID
    public func getEntity(id: String) async -> Entity? {
        return entities[id]
    }

    /// Reset all entities (for testing)

    /// Resolve multiple entity IDs to names (batch operation)
    public func resolveNames(entityIds: [String]) async -> [String: String] {
        var result: [String: String] = [:]

        for id in entityIds {
            if let entity = await getEntity(id: id) {
                result[id] = entity.canonicalName
            }
        }

        return result
    }
    public func reset() async {
        entities.removeAll()
        nameIndex.removeAll()
        cache.clear()
    }
}

// MARK: - VectorIndexManager Extension

extension VectorIndexManager {
    /// Embed a string using NLEmbedding
    func embedString(_ text: String) async throws -> Data? {
        guard #available(macOS 15, *) else {
            return nil
        }

        // Use NLEmbedding.sentenceEmbedding
        guard let embedding = NLEmbedding.sentenceEmbedding(for: .english)?.vector(for: text) else {
            return nil
        }

        // Convert to Data
        let floats: [Float] = embedding.map { Float($0) }
        return MemoryEmbedding.encodeEmbedding(floats)
    }
}
