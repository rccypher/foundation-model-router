//
//  PerformanceTestUtilities.swift
//  Foundation Model Router Tests
//
//  Utilities for performance baseline testing
//

import Foundation

/// Performance measurement utilities
public struct PerformanceTestUtilities {

    /// Measure the time taken to execute an async operation
    public static func measure(
        iterations: Int = 10,
        warmup: Int = 2,
        operation: @escaping () async throws -> Void
    ) async throws -> PerformanceMetrics {
        var timings: [TimeInterval] = []

        // Warmup runs (not measured)
        for _ in 0..<warmup {
            try await operation()
        }

        // Measured runs
        for _ in 0..<iterations {
            let start = CFAbsoluteTimeGetCurrent()
            try await operation()
            let end = CFAbsoluteTimeGetCurrent()
            timings.append(end - start)
        }

        return PerformanceMetrics(timings: timings)
    }

    /// Measure the time taken to execute a synchronous operation
    public static func measureSync(
        iterations: Int = 10,
        warmup: Int = 2,
        operation: @escaping () throws -> Void
    ) throws -> PerformanceMetrics {
        var timings: [TimeInterval] = []

        // Warmup runs (not measured)
        for _ in 0..<warmup {
            try operation()
        }

        // Measured runs
        for _ in 0..<iterations {
            let start = CFAbsoluteTimeGetCurrent()
            try operation()
            let end = CFAbsoluteTimeGetCurrent()
            timings.append(end - start)
        }

        return PerformanceMetrics(timings: timings)
    }
}

/// Performance metrics for an operation
public struct PerformanceMetrics: CustomStringConvertible {
    public let timings: [TimeInterval]
    public let iterations: Int
    public let min: TimeInterval
    public let max: TimeInterval
    public let mean: TimeInterval
    public let median: TimeInterval
    public let p50: TimeInterval
    public let p95: TimeInterval
    public let p99: TimeInterval

    public init(timings: [TimeInterval]) {
        self.timings = timings
        self.iterations = timings.count

        let sorted = timings.sorted()
        self.min = sorted.first ?? 0
        self.max = sorted.last ?? 0
        self.mean = timings.reduce(0, +) / Double(timings.count)
        self.median = sorted[sorted.count / 2]

        // Percentiles
        self.p50 = sorted[Int(Double(sorted.count) * 0.50)]
        self.p95 = sorted[Swift.min(Int(Double(sorted.count) * 0.95), sorted.count - 1)]
        self.p99 = sorted[Swift.min(Int(Double(sorted.count) * 0.99), sorted.count - 1)]
    }

    public var description: String {
        """
        Performance Metrics (\(iterations) iterations):
          Min:    \(formatTime(min))
          Max:    \(formatTime(max))
          Mean:   \(formatTime(mean))
          Median: \(formatTime(median))
          P50:    \(formatTime(p50))
          P95:    \(formatTime(p95))
          P99:    \(formatTime(p99))
        """
    }

    private func formatTime(_ time: TimeInterval) -> String {
        if time < 0.001 {
            return String(format: "%.2f µs", time * 1_000_000)
        } else if time < 1.0 {
            return String(format: "%.2f ms", time * 1000)
        } else {
            return String(format: "%.2f s", time)
        }
    }

    /// Check if all timings are below a threshold
    public func isAllBelow(_ threshold: TimeInterval) -> Bool {
        return max <= threshold
    }

    /// Check if P95 is below a threshold
    public func isP95Below(_ threshold: TimeInterval) -> Bool {
        return p95 <= threshold
    }

    /// Check if P99 is below a threshold
    public func isP99Below(_ threshold: TimeInterval) -> Bool {
        return p99 <= threshold
    }
}

/// Performance profile for an operation
public struct PerformanceProfile: CustomStringConvertible {
    public let operation: String
    public let metrics: PerformanceMetrics

    public init(operation: String, metrics: PerformanceMetrics) {
        self.operation = operation
        self.metrics = metrics
    }

    public var description: String {
        """
        \(operation):
        \(metrics)
        """
    }

    /// Generate a summary report from multiple profiles
    public static func report(_ profiles: [PerformanceProfile]) -> String {
        var report = "Performance Report\n"
        report += "===================\n\n"

        for profile in profiles {
            report += profile.description
            report += "\n\n"
        }

        return report
    }
}
