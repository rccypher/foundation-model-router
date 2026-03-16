//
//  VectorIndexManager.swift
//  Foundation Model Router
//
//  Hybrid BM25 + vector search for memory retrieval.
//  Implements FR-220-224.
//

import Foundation
import NaturalLanguage
import Models

/// Search result combining BM25 and vector scores
public struct SearchResult: Sendable {
    public let memory: Memory
    public let score: Double        // Combined 0-1
    public let bm25Score: Double
    public let vectorScore: Double

    public init(memory: Memory, score: Double, bm25Score: Double, vectorScore: Double) {
        self.memory = memory
        self.score = score
        self.bm25Score = bm25Score
        self.vectorScore = vectorScore
    }
}

/// Vector index manager with BM25 hybrid search
public actor VectorIndexManager {

    // MARK: - Properties

    private let store: MemoryStore
    private var vectorIndex: [String: [Double]] = [:] // memoryId -> embedding
    private var isIndexBuilt = false
    private var embeddingModel: Any? // NLEmbedding (macOS 15+)

    // MARK: - Initialization

    public init(store: MemoryStore) {
        self.store = store
    }

    // MARK: - Index Management

    /// Rebuild vector index from all memories (lazy initialization)
    public func rebuild(from memories: [Memory]) async throws {
        guard #available(macOS 15, *) else {
            // NLEmbedding unavailable, skip vector index
            isIndexBuilt = false
            return
        }

        // Initialize embedding model if needed
        if embeddingModel == nil {
            embeddingModel = NLEmbedding.sentenceEmbedding(for: .english)
        }

        guard let model = embeddingModel as? NLEmbedding else {
            isIndexBuilt = false
            return
        }

        // Build index
        vectorIndex.removeAll()

        for memory in memories {
            if let embedding = model.vector(for: memory.content) {
                vectorIndex[memory.id] = embedding
            }
        }

        isIndexBuilt = true
    }

    /// Add memory to index incrementally
    public func add(memory: Memory) async throws {
        guard #available(macOS 15, *) else {
            return
        }

        // Initialize model if needed
        if embeddingModel == nil {
            embeddingModel = NLEmbedding.sentenceEmbedding(for: .english)
        }

        guard let model = embeddingModel as? NLEmbedding else {
            return
        }

        // Add to index
        guard let embedding = model.vector(for: memory.content) else {
            return
        }

        vectorIndex[memory.id] = embedding

        // Store embedding in database (convert to Float for storage)
        let embeddingFloats: [Float] = embedding.map { Float($0) }
        let embeddingData = MemoryEmbedding.encodeEmbedding(embeddingFloats)
        let memoryEmbedding = MemoryEmbedding(
            memoryId: memory.id,
            embedding: embeddingData,
            embeddingModel: "NLEmbedding-512"
        )
        try? await store.storeEmbedding(memoryEmbedding)
    }

    // MARK: - Search

    /// Hybrid search: BM25 + vector similarity
    /// - Parameters:
    ///   - query: Search query
    ///   - topK: Number of results to return
    ///   - timeout: Timeout in seconds (default 0.05s = 50ms)
    /// - Returns: Ranked search results
    public func search(query: String, topK: Int = 10, timeout: TimeInterval = 0.05) async throws -> [SearchResult] {
        // Run BM25 and vector search in parallel with timeout
        let results = try await withTimeout(seconds: timeout) {
            async let bm25Results = self.searchBM25(query: query, topK: topK)
            async let vectorResults = self.searchVector(query: query, topK: topK)

            let bm25 = try await bm25Results
            let vector = try await vectorResults

            return (bm25, vector)
        }

        // Combine scores
        return combineResults(bm25: results.0, vector: results.1, topK: topK)
    }

    /// BM25-based search using FTS
    private func searchBM25(query: String, topK: Int) async throws -> [(Memory, Double)] {
        let memories = try await store.searchFreetext(query)

        // Simple BM25 approximation: rank by match quality
        let rankedMemories = memories.enumerated().map { index, memory -> (Memory, Double) in
            // Normalize rank-based score to 0-1
            let score = 1.0 - (Double(index) / Double(max(memories.count, 1)))
            return (memory, score)
        }

        return Array(rankedMemories.prefix(topK))
    }

    /// Vector similarity search
    private func searchVector(query: String, topK: Int) async throws -> [(Memory, Double)] {
        guard #available(macOS 15, *) else {
            return []
        }

        guard isIndexBuilt, let model = embeddingModel as? NLEmbedding else {
            return []
        }

        // Get query embedding
        guard let queryEmbedding = model.vector(for: query) else {
            return []
        }

        // Compute cosine similarity with all indexed memories
        var similarities: [(String, Double)] = []

        for (memoryId, memoryEmbedding) in vectorIndex {
            let similarity = cosineSimilarity(queryEmbedding, memoryEmbedding)
            similarities.append((memoryId, similarity))
        }

        // Sort by similarity descending
        similarities.sort { $0.1 > $1.1 }

        // Get top-K memories
        let topMemoryIds = similarities.prefix(topK)

        var results: [(Memory, Double)] = []
        for (memoryId, score) in topMemoryIds {
            if let memory = try? await store.get(id: memoryId) {
                results.append((memory, score))
            }
        }

        return results
    }

    /// Combine BM25 and vector search results
    private func combineResults(
        bm25: [(Memory, Double)],
        vector: [(Memory, Double)],
        topK: Int
    ) -> [SearchResult] {
        var combined: [String: (Memory, Double, Double)] = [:] // id -> (memory, bm25Score, vectorScore)

        // Add BM25 results
        for (memory, score) in bm25 {
            combined[memory.id] = (memory, score, 0.0)
        }

        // Merge vector results
        for (memory, score) in vector {
            if var existing = combined[memory.id] {
                existing.2 = score // Update vector score
                combined[memory.id] = existing
            } else {
                combined[memory.id] = (memory, 0.0, score)
            }
        }

        // Calculate combined scores
        let results = combined.values.map { (memory, bm25Score, vectorScore) -> SearchResult in
            let combinedScore = self.score(bm25: bm25Score, vectorSimilarity: vectorScore)
            return SearchResult(
                memory: memory,
                score: combinedScore,
                bm25Score: bm25Score,
                vectorScore: vectorScore
            )
        }

        // Sort by combined score descending
        let sorted = results.sorted { $0.score > $1.score }

        return Array(sorted.prefix(topK))
    }

    /// Combine BM25 and vector scores (FR-223)
    public func score(bm25: Double, vectorSimilarity: Double) -> Double {
        // Weighted combination: 50% BM25, 50% vector
        return 0.5 * bm25 + 0.5 * vectorSimilarity
    }

    // MARK: - Utilities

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

    /// Execute operation with timeout
    private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw VectorIndexError.timeout
            }

            guard let result = try await group.next() else {
                throw VectorIndexError.timeout
            }

            group.cancelAll()
            return result
        }
    }
}

// MARK: - Errors

public enum VectorIndexError: Error {
    case timeout
    case indexNotBuilt
    case embeddingUnavailable
}
