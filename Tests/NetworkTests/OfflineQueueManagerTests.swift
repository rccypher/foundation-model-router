//
//  OfflineQueueManagerTests.swift
//  Foundation Model Router
//
//  Unit tests for OfflineQueueManager.
//

import XCTest
@testable import NetworkMonitoring
@testable import Models

final class OfflineQueueManagerTests: XCTestCase {
    var queueManager: OfflineQueueManager!

    override func setUp() async throws {
        queueManager = OfflineQueueManager.shared
        try await queueManager.clearAll()
    }

    override func tearDown() async throws {
        try await queueManager.clearAll()
    }

    // MARK: - Enqueue Tests

    func testEnqueueQuery() async throws {
        // When
        try await queueManager.enqueue(query: "Test query", tier: .tier2)

        // Then
        let count = await queueManager.count()
        XCTAssertEqual(count, 1)
    }

    func testEnqueueMultipleQueries() async throws {
        // When
        try await queueManager.enqueue(query: "Query 1", tier: .tier2)
        try await queueManager.enqueue(query: "Query 2", tier: .tier3)
        try await queueManager.enqueue(query: "Query 3", tier: nil)

        // Then
        let count = await queueManager.count()
        XCTAssertEqual(count, 3)
    }

    func testEnqueueQueueFull() async throws {
        // Given - Fill the queue to max capacity
        for i in 0..<OfflineQueueManager.maxQueueSize {
            try await queueManager.enqueue(query: "Query \(i)", tier: .tier2)
        }

        // When - Try to add one more
        do {
            try await queueManager.enqueue(query: "Overflow query", tier: .tier2)
            XCTFail("Should throw queueFull error")
        } catch let error as OfflineQueueError {
            // Then
            XCTAssertEqual(error, .queueFull)
        }
    }

    // MARK: - Dequeue Tests

    func testDequeueQuery() async throws {
        // Given
        try await queueManager.enqueue(query: "Test query", tier: .tier2)

        // When
        let query = try await queueManager.dequeue()

        // Then
        XCTAssertNotNil(query)
        XCTAssertEqual(query?.queryText, "Test query")
        XCTAssertEqual(query?.tierOverride, .tier2)
    }

    func testDequeueEmptyQueue() async throws {
        // When
        let query = try await queueManager.dequeue()

        // Then
        XCTAssertNil(query)
    }

    // MARK: - GetAll Tests

    func testGetAllQueries() async throws {
        // Given
        try await queueManager.enqueue(query: "Query 1", tier: .tier2)
        try await queueManager.enqueue(query: "Query 2", tier: .tier3)

        // When
        let queries = await queueManager.getAll()

        // Then
        XCTAssertEqual(queries.count, 2)
        XCTAssertEqual(queries[0].queryText, "Query 1")
        XCTAssertEqual(queries[1].queryText, "Query 2")
    }

    // MARK: - Delete Tests

    func testDeleteQuery() async throws {
        // Given
        try await queueManager.enqueue(query: "Query 1", tier: .tier2)
        let queries = await queueManager.getAll()
        let queryID = queries[0].id

        // When
        try await queueManager.deleteQueued(queryID: queryID)

        // Then
        let count = await queueManager.count()
        XCTAssertEqual(count, 0)
    }

    func testDeleteNonexistentQuery() async throws {
        // When
        let randomID = UUID()
        try await queueManager.deleteQueued(queryID: randomID)

        // Then - Should not throw, just no-op
        let count = await queueManager.count()
        XCTAssertEqual(count, 0)
    }

    // MARK: - Clear Tests

    func testClearAll() async throws {
        // Given
        try await queueManager.enqueue(query: "Query 1", tier: .tier2)
        try await queueManager.enqueue(query: "Query 2", tier: .tier3)

        // When
        try await queueManager.clearAll()

        // Then
        let count = await queueManager.count()
        XCTAssertEqual(count, 0)
    }

    // MARK: - Count Tests

    func testCountEmptyQueue() async throws {
        // When
        let count = await queueManager.count()

        // Then
        XCTAssertEqual(count, 0)
    }

    func testCountWithQueries() async throws {
        // Given
        try await queueManager.enqueue(query: "Query 1", tier: .tier2)
        try await queueManager.enqueue(query: "Query 2", tier: .tier3)

        // When
        let count = await queueManager.count()

        // Then
        XCTAssertEqual(count, 2)
    }

    // MARK: - OfflineQuery Tests

    func testOfflineQueryCreation() {
        // When
        let query = OfflineQuery(
            queryText: "Test query",
            tierOverride: .tier3,
            retryCount: 0
        )

        // Then
        XCTAssertEqual(query.queryText, "Test query")
        XCTAssertEqual(query.tierOverride, .tier3)
        XCTAssertEqual(query.retryCount, 0)
        XCTAssertNil(query.dispatchError)
    }

    func testOfflineQueryWithError() {
        // When
        var query = OfflineQuery(
            queryText: "Test query",
            tierOverride: .tier2,
            retryCount: 1
        )
        query.dispatchError = "Network error"

        // Then
        XCTAssertEqual(query.dispatchError, "Network error")
        XCTAssertEqual(query.retryCount, 1)
    }
}

// MARK: - OfflineQueueError Tests

extension OfflineQueueManagerTests {
    func testOfflineQueueErrorEquality() {
        // Given
        let error1 = OfflineQueueError.queueFull
        let error2 = OfflineQueueError.queueFull

        // Then
        XCTAssertEqual(error1.localizedDescription, error2.localizedDescription)
    }

    func testOfflineQueueErrorDescription() {
        // Given
        let queueFullError = OfflineQueueError.queueFull
        let queryNotFoundError = OfflineQueueError.queryNotFound

        // Then
        XCTAssertTrue(queueFullError.localizedDescription.contains("full"))
        XCTAssertTrue(queryNotFoundError.localizedDescription.contains("not found"))
    }
}
