import XCTest

/// Tests for response caching functionality
final class CachingTests: XCTestCase {
    var cache: ResponseCache!

    override func setUp() async throws {
        try await super.setUp()
        cache = ResponseCache()
    }

    override func tearDown() async throws {
        try await super.tearDown()
        await cache.clear()
    }

    func testCacheSetAndGet() async throws {
        let testData = ["key": "value"]
        await cache.set("test-key", value: testData, ttl: 30)

        let retrieved: [String: String]? = await cache.get("test-key")
        XCTAssertEqual(retrieved, testData)
    }

    func testCacheExpiration() async throws {
        let testData = ["key": "value"]
        await cache.set("expire-key", value: testData, ttl: 0.01)

        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 second

        let retrieved: [String: String]? = await cache.get("expire-key")
        XCTAssertNil(retrieved)
    }

    func testCacheInvalidation() async throws {
        let testData = ["key": "value"]
        await cache.set("test-key", value: testData, ttl: 30)

        await cache.invalidate("test-key")

        let retrieved: [String: String]? = await cache.get("test-key")
        XCTAssertNil(retrieved)
    }

    func testCachePatternInvalidation() async throws {
        await cache.set("pending_verifications_50", value: ["data": "1"], ttl: 30)
        await cache.set("pending_verifications_100", value: ["data": "2"], ttl: 30)
        await cache.set("other_key", value: ["data": "3"], ttl: 30)

        await cache.invalidatePattern("pending_verifications_*")

        let retrieved1: [String: String]? = await cache.get("pending_verifications_50")
        let retrieved2: [String: String]? = await cache.get("pending_verifications_100")
        let retrieved3: [String: String]? = await cache.get("other_key")

        XCTAssertNil(retrieved1)
        XCTAssertNil(retrieved2)
        XCTAssertNotNil(retrieved3)
    }

    func testClearCache() async throws {
        await cache.set("key1", value: ["data": "1"], ttl: 30)
        await cache.set("key2", value: ["data": "2"], ttl: 30)

        var stats = await cache.getStats()
        XCTAssertEqual(stats.itemCount, 2)

        await cache.clear()

        stats = await cache.getStats()
        XCTAssertEqual(stats.itemCount, 0)
    }

    func testCacheStatistics() async throws {
        await cache.set("key1", value: ["data": "1"], ttl: 30)
        await cache.set("key2", value: ["data": "2"], ttl: 30)

        // Trigger hits
        let _: [String: String]? = await cache.get("key1")
        let _: [String: String]? = await cache.get("key1")
        let _: [String: String]? = await cache.get("key2")

        let stats = await cache.getStats()
        XCTAssertGreaterThan(stats.hitRate, 0)
        XCTAssertEqual(stats.itemCount, 2)
    }

    func testCacheHitRate() async throws {
        await cache.set("key1", value: ["data": "1"], ttl: 30)

        // Make 10 requests, 5 hits and 5 misses
        for i in 0..<10 {
            if i % 2 == 0 {
                let _: [String: String]? = await cache.get("key1")
            } else {
                let _: [String: String]? = await cache.get("missing-key")
            }
        }

        let hitRate = await cache.getHitRate()
        XCTAssertGreaterThan(hitRate, 0)
        XCTAssertLessThan(hitRate, 1.0)
    }

    func testConcurrentCacheAccess() async throws {
        let tasks = (0..<100).map { i in
            Task {
                await cache.set("key-\(i)", value: ["index": i], ttl: 30)
            }
        }

        for task in tasks {
            await task.value
        }

        let stats = await cache.getStats()
        XCTAssertEqual(stats.itemCount, 100)
    }

    func testLargeCacheValues() async throws {
        let largeData = Array(repeating: "x", count: 10000).joined()
        await cache.set("large-key", value: ["data": largeData], ttl: 30)

        let retrieved: [String: String]? = await cache.get("large-key")
        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?["data"]?.count, 10000)
    }

    func testMemoryManagement() async throws {
        // Set many items and verify memory is tracked
        for i in 0..<1000 {
            await cache.set("key-\(i)", value: ["data": "value"], ttl: 30)
        }

        let stats = await cache.getStats()
        XCTAssertGreaterThan(stats.memoryUsage, 0)
    }
}
