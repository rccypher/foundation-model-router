import Foundation
import os.log

/// Logging system for GraphQL API requests and tracing
public actor RequestLogger {
    private let osLog = OSLog(subsystem: "com.graphql.api", category: "requests")
    private var requestLog: [RequestLogEntry] = []
    private let maxLogEntries = 10000
    private let lock = NSLock()

    public init() {}

    // MARK: - Logging Methods

    /// Log a query resolution
    public func logQueryResolution(
        traceId: String,
        query: String,
        duration: TimeInterval,
        itemCount: Int
    ) {
        let entry = RequestLogEntry(
            traceId: traceId,
            type: .query,
            name: query,
            duration: duration,
            itemCount: itemCount,
            status: "success",
            timestamp: Date()
        )

        recordEntry(entry)
        os_log(
            "Query: %s [%s] - Duration: %.3fms, Items: %d",
            log: osLog,
            type: .debug,
            query,
            traceId,
            duration * 1000,
            itemCount
        )
    }

    /// Log a mutation execution
    public func logMutationExecution(
        traceId: String,
        mutation: String,
        duration: TimeInterval,
        success: Bool,
        itemCount: Int = 1
    ) {
        let entry = RequestLogEntry(
            traceId: traceId,
            type: .mutation,
            name: mutation,
            duration: duration,
            itemCount: itemCount,
            status: success ? "success" : "failed",
            timestamp: Date()
        )

        recordEntry(entry)
        os_log(
            "Mutation: %s [%s] - Duration: %.3fms, Status: %s",
            log: osLog,
            type: success ? .debug : .error,
            mutation,
            traceId,
            duration * 1000,
            success ? "success" : "failed"
        )
    }

    /// Log an error
    public func logError(
        traceId: String,
        error: Error,
        query: String? = nil,
        mutation: String? = nil
    ) {
        let operationName = query ?? mutation ?? "unknown"
        let entry = RequestLogEntry(
            traceId: traceId,
            type: query != nil ? .query : .mutation,
            name: operationName,
            duration: 0,
            itemCount: 0,
            status: "error",
            timestamp: Date()
        )

        recordEntry(entry)
        os_log(
            "Error [%s]: %s - %s",
            log: osLog,
            type: .error,
            traceId,
            operationName,
            error.localizedDescription
        )
    }

    /// Log cache hit
    public func logCacheHit(traceId: String, key: String) {
        os_log(
            "Cache HIT [%s]: %s",
            log: osLog,
            type: .debug,
            traceId,
            key
        )
    }

    /// Log cache miss
    public func logCacheMiss(traceId: String, key: String) {
        os_log(
            "Cache MISS [%s]: %s",
            log: osLog,
            type: .debug,
            traceId,
            key
        )
    }

    /// Log authentication event
    public func logAuthentication(
        traceId: String,
        method: String,
        success: Bool
    ) {
        os_log(
            "Auth [%s] (%s): %s",
            log: osLog,
            type: success ? .debug : .error,
            traceId,
            method,
            success ? "success" : "failed"
        )
    }

    /// Log rate limiting
    public func logRateLimit(traceId: String, userId: String, limit: Int) {
        os_log(
            "Rate Limit [%s] User: %s - Limit: %d",
            log: osLog,
            type: .warning,
            traceId,
            userId,
            limit
        )
    }

    // MARK: - Log Retrieval

    /// Get recent log entries
    public func getRecentLogs(count: Int = 100) -> [RequestLogEntry] {
        lock.lock()
        defer { lock.unlock() }

        return Array(requestLog.suffix(count))
    }

    /// Get logs for specific trace
    public func getLogsForTrace(_ traceId: String) -> [RequestLogEntry] {
        lock.lock()
        defer { lock.unlock() }

        return requestLog.filter { $0.traceId == traceId }
    }

    /// Get performance statistics
    public func getPerformanceStats() -> PerformanceStats {
        lock.lock()
        defer { lock.unlock() }

        let queries = requestLog.filter { $0.type == .query }
        let mutations = requestLog.filter { $0.type == .mutation }

        let avgQueryDuration = queries.isEmpty ? 0 : queries.map { $0.duration }.reduce(0, +) / Double(queries.count)
        let avgMutationDuration = mutations.isEmpty ? 0 : mutations.map { $0.duration }.reduce(0, +) / Double(mutations.count)
        let errorCount = requestLog.filter { $0.status == "error" }.count

        return PerformanceStats(
            totalRequests: requestLog.count,
            queryCount: queries.count,
            mutationCount: mutations.count,
            avgQueryDuration: avgQueryDuration,
            avgMutationDuration: avgMutationDuration,
            errorCount: errorCount,
            errorRate: requestLog.isEmpty ? 0 : Double(errorCount) / Double(requestLog.count)
        )
    }

    /// Clear logs
    public func clearLogs() {
        lock.lock()
        defer { lock.unlock() }

        requestLog.removeAll()
    }

    // MARK: - Private Helpers

    private func recordEntry(_ entry: RequestLogEntry) {
        lock.lock()
        defer { lock.unlock() }

        requestLog.append(entry)

        // Keep log size manageable
        if requestLog.count > maxLogEntries {
            requestLog.removeFirst(requestLog.count - maxLogEntries)
        }
    }
}

// MARK: - Types

public struct RequestLogEntry: Codable {
    public enum OperationType: String, Codable {
        case query
        case mutation
        case subscription
    }

    public let traceId: String
    public let type: OperationType
    public let name: String
    public let duration: TimeInterval
    public let itemCount: Int
    public let status: String
    public let timestamp: Date

    public var durationMs: Double {
        duration * 1000
    }
}

public struct PerformanceStats: Codable {
    public let totalRequests: Int
    public let queryCount: Int
    public let mutationCount: Int
    public let avgQueryDuration: TimeInterval
    public let avgMutationDuration: TimeInterval
    public let errorCount: Int
    public let errorRate: Double

    public var avgQueryDurationMs: Double {
        avgQueryDuration * 1000
    }

    public var avgMutationDurationMs: Double {
        avgMutationDuration * 1000
    }
}
