//
//  ConnectivityMonitorTests.swift
//  Foundation Model Router Tests
//
//  Tests for network connectivity monitoring
//  Target: >70% coverage
//

import XCTest
@testable import Session

final class ConnectivityMonitorTests: XCTestCase {
    var mockMonitor: MockConnectivityMonitor!

    override func setUp() async throws {
        try await super.setUp()
        mockMonitor = MockConnectivityMonitor(initialState: .online)
    }

    override func tearDown() async throws {
        mockMonitor = nil
        try await super.tearDown()
    }

    // MARK: - State Transition Tests

    func testOfflineToOnlineTransition() async throws {
        // Start offline
        mockMonitor.simulateOffline()
        XCTAssertEqual(mockMonitor.currentState, .offline)

        // Transition to online
        mockMonitor.simulateOnline()
        XCTAssertEqual(mockMonitor.currentState, .wifi)
    }

    func testOnlineToOfflineTransition() async throws {
        // Start online
        mockMonitor.simulateOnline()
        XCTAssertEqual(mockMonitor.currentState, .wifi)

        // Transition to offline
        mockMonitor.simulateOffline()
        XCTAssertEqual(mockMonitor.currentState, .offline)
    }

    func testCellularTransition() async throws {
        // Switch to cellular
        mockMonitor.simulateCellular()
        XCTAssertEqual(mockMonitor.currentState, .cellular)
    }

    // MARK: - Interface Detection Tests

    func testWiFiDetection() async throws {
        mockMonitor.simulateOnline()
        XCTAssertEqual(mockMonitor.currentState, .wifi)
    }

    func testCellularDetection() async throws {
        mockMonitor.simulateCellular()
        XCTAssertEqual(mockMonitor.currentState, .cellular)
    }

    // MARK: - Reachability Check Tests

    func testReachabilityCheck() async throws {
        // Online should be reachable
        mockMonitor.simulateOnline()
        let reachable = await mockMonitor.checkReachability()
        XCTAssertTrue(reachable)
        XCTAssertTrue(mockMonitor.checkReachabilityCalled)
    }

    func testUnreachableCheck() async throws {
        // Offline should not be reachable
        mockMonitor.simulateOffline()
        let reachable = await mockMonitor.checkReachability()
        XCTAssertFalse(reachable)
    }

    // MARK: - Flaky Connection Tests

    func testFlakyConnection() async throws {
        // Simulate rapid state changes
        await mockMonitor.simulateFlaky(transitions: 5, interval: 0.05)

        // Should handle rapid transitions without crashing
        XCTAssertNotNil(mockMonitor.currentState)
    }

    // MARK: - Monitoring Control Tests

    func testStartMonitoring() async throws {
        mockMonitor.startMonitoring()
        XCTAssertTrue(mockMonitor.startMonitoringCalled)
    }

    func testStopMonitoring() async throws {
        mockMonitor.stopMonitoring()
        XCTAssertTrue(mockMonitor.stopMonitoringCalled)
    }

    // MARK: - Publisher Tests

    func testStatePublisher() async throws {
        var receivedStates: [MockConnectivityMonitor.NetworkState] = []

        let cancellable = mockMonitor.statePublisher.sink { state in
            receivedStates.append(state)
        }

        // Change state
        mockMonitor.simulateOffline()
        mockMonitor.simulateOnline()

        // Give publisher time to emit
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1s

        XCTAssertGreaterThan(receivedStates.count, 0)
        cancellable.cancel()
    }
}
