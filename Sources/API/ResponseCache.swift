import Foundation

/// Handles GraphQL response caching with TTL support
public actor ResponseCache {
    private var cache: [String: CacheEntry] = [:]
    private let lock = NSLock()
    private var hitCount = 0
    private var totalRequests = 0
    private let cleanupInterval: TimeInterval = 60.0
    private var cleanupTask: Task<Void, Never>?

    public init() {
        self.cleanupTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(cleanupInterval * 1_000_000_000))
                await cleanup()
            }
        }
    }

    deinit {
        cleanupTask?.cancel()
    }

    // MARK: - Cache Operations

    /// Get value from cache
    public func get<T: Codable>(_ key: String) -> T? {
        lock.lock()
        defer { lock.unlock() }

        totalRequests += 1

        guard let entry = cache[key] else {
            return nil
        }

        // Check if expired
        if entry.isExpired {
            cache.removeValue(forKey: key)
            return nil
        }

        hitCount += 1
        return entry.value as? T
    }

    /// Set value in cache with TTL
    public func set<T: Codable>(_ key: String, value: T, ttl: TimeInterval = 30.0) {
        lock.lock()
        defer { lock.unlock() }

        let expiresAt = Date().addingTimeInterval(ttl)
        cache[key] = CacheEntry(value: value, expiresAt: expiresAt)
    }

    /// Invalidate specific key
    public func invalidate(_ key: String) {
        lock.lock()
        defer { lock.unlock() }

        cache.removeValue(forKey: key)
    }

    /// Invalidate keys matching pattern (e.g., "pending_verifications_*")
    public func invalidatePattern(_ pattern: String) {
        lock.lock()
        defer { lock.unlock() }

        let regex = pattern
            .replacingOccurrences(of: ".", with: "\\.")
            .replacingOccurrences(of: "*", with: ".*")

        guard let regex = try? NSRegularExpression(pattern: "^\(regex)$") else {
            return
        }

        let keys = Array(cache.keys)
        for key in keys {
            if regex.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) != nil {
                cache.removeValue(forKey: key)
            }
        }
    }

    /// Clear all cache
    public func clear() {
        lock.lock()
        defer { lock.unlock() }

        cache.removeAll()
    }

    /// Get cache statistics
    public func getStats() -> CacheStats {
        lock.lock()
        defer { lock.unlock() }

        return CacheStats(
            itemCount: cache.count,
            hitRate: totalRequests > 0 ? Double(hitCount) / Double(totalRequests) : 0.0,
            memoryUsage: estimateMemoryUsage()
        )
    }

    /// Get cache hit rate
    public func getHitRate() -> Double {
        lock.lock()
        defer { lock.unlock() }

        guard totalRequests > 0 else { return 0.0 }
        return Double(hitCount) / Double(totalRequests)
    }

    // MARK: - Private Helpers

    private func cleanup() {
        lock.lock()
        defer { lock.unlock() }

        let now = Date()
        cache = cache.filter { !$0.value.isExpired }
    }

    private func estimateMemoryUsage() -> Int {
        // Rough estimation based on number of items
        return cache.count * 1024 // Assume ~1KB per entry on average
    }
}

// MARK: - Cache Entry

private struct CacheEntry {
    let value: Codable
    let expiresAt: Date

    var isExpired: Bool {
        Date() > expiresAt
    }
}

// MARK: - Cache Statistics

public struct CacheStats: Codable {
    public let itemCount: Int
    public let hitRate: Double
    public let memoryUsage: Int
}
