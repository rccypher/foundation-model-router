import Foundation

/// Rate limiter for GraphQL API requests
public actor RateLimiter {
    private var requestBuckets: [String: RequestBucket] = [:]
    private let requestsPerMinute: Int
    private let requestsPerHour: Int
    private let lock = NSLock()
    private let logger: RequestLogger?

    public init(
        requestsPerMinute: Int = 60,
        requestsPerHour: Int = 1000,
        logger: RequestLogger? = nil
    ) {
        self.requestsPerMinute = requestsPerMinute
        self.requestsPerHour = requestsPerHour
        self.logger = logger
    }

    // MARK: - Rate Limiting

    /// Check if request should be allowed
    public func checkLimit(userId: String, traceId: String) async throws {
        lock.lock()
        defer { lock.unlock() }

        let bucket = getBucket(for: userId)

        // Check minute limit
        bucket.cleanupOldRequests(olderThan: Date().addingTimeInterval(-60))

        let minuteRequests = bucket.getRequests(within: 60)
        guard minuteRequests.count < requestsPerMinute else {
            await logger?.logRateLimit(traceId: traceId, userId: userId, limit: requestsPerMinute)
            throw RateLimitError.minuteLimitExceeded(minuteRequests.count, requestsPerMinute)
        }

        // Check hour limit
        let hourRequests = bucket.getRequests(within: 3600)
        guard hourRequests.count < requestsPerHour else {
            await logger?.logRateLimit(traceId: traceId, userId: userId, limit: requestsPerHour)
            throw RateLimitError.hourLimitExceeded(hourRequests.count, requestsPerHour)
        }

        // Record request
        bucket.recordRequest(traceId: traceId)
    }

    /// Get remaining requests for user
    public func getRemainingRequests(userId: String) -> RemainingRequests {
        lock.lock()
        defer { lock.unlock() }

        let bucket = getBucket(for: userId)
        bucket.cleanupOldRequests(olderThan: Date().addingTimeInterval(-3600))

        let minuteRequests = bucket.getRequests(within: 60)
        let hourRequests = bucket.getRequests(within: 3600)

        return RemainingRequests(
            remainingMinute: max(0, requestsPerMinute - minuteRequests.count),
            remainingHour: max(0, requestsPerHour - hourRequests.count),
            resetMinuteAt: minuteRequests.isEmpty ? Date() : minuteRequests.first!.addingTimeInterval(60),
            resetHourAt: hourRequests.isEmpty ? Date() : hourRequests.first!.addingTimeInterval(3600)
        )
    }

    /// Get statistics
    public func getStatistics() -> RateLimitStats {
        lock.lock()
        defer { lock.unlock() }

        let allRequests = requestBuckets.values.map { $0.requests }.flatMap { $0 }
        let uniqueUsers = requestBuckets.count

        return RateLimitStats(
            totalRequests: allRequests.count,
            uniqueUsers: uniqueUsers,
            avgRequestsPerUser: uniqueUsers > 0 ? allRequests.count / uniqueUsers : 0,
            peakHourRequestCount: allRequests.filter { $0 > Date().addingTimeInterval(-3600) }.count
        )
    }

    /// Reset user limits
    public func resetUser(_ userId: String) {
        lock.lock()
        defer { lock.unlock() }

        requestBuckets.removeValue(forKey: userId)
    }

    /// Reset all limits
    public func resetAll() {
        lock.lock()
        defer { lock.unlock() }

        requestBuckets.removeAll()
    }

    // MARK: - Private Helpers

    private func getBucket(for userId: String) -> RequestBucket {
        if let bucket = requestBuckets[userId] {
            return bucket
        }

        let newBucket = RequestBucket()
        requestBuckets[userId] = newBucket
        return newBucket
    }
}

// MARK: - Request Bucket

private class RequestBucket {
    var requests: [Date] = []
    private let lock = NSLock()

    func recordRequest(traceId: String) {
        lock.lock()
        defer { lock.unlock() }

        requests.append(Date())

        // Keep memory usage reasonable
        if requests.count > 10000 {
            requests.removeFirst(requests.count - 5000)
        }
    }

    func getRequests(within seconds: TimeInterval) -> [Date] {
        lock.lock()
        defer { lock.unlock() }

        let cutoff = Date().addingTimeInterval(-seconds)
        return requests.filter { $0 > cutoff }
    }

    func cleanupOldRequests(olderThan date: Date) {
        lock.lock()
        defer { lock.unlock() }

        requests.removeAll { $0 < date }
    }
}

// MARK: - Types

public struct RemainingRequests: Codable {
    public let remainingMinute: Int
    public let remainingHour: Int
    public let resetMinuteAt: Date
    public let resetHourAt: Date
}

public struct RateLimitStats: Codable {
    public let totalRequests: Int
    public let uniqueUsers: Int
    public let avgRequestsPerUser: Int
    public let peakHourRequestCount: Int
}

// MARK: - Errors

public enum RateLimitError: Error, LocalizedError {
    case minuteLimitExceeded(Int, Int)
    case hourLimitExceeded(Int, Int)

    public var errorDescription: String? {
        switch self {
        case .minuteLimitExceeded(let current, let limit):
            return "Rate limit exceeded (minute): \(current)/\(limit)"
        case .hourLimitExceeded(let current, let limit):
            return "Rate limit exceeded (hour): \(current)/\(limit)"
        }
    }
}
