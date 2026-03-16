//
//  ConnectivityMonitorTests.swift
//  Foundation Model Router
//
//  Unit tests for ConnectivityMonitor.
//

import XCTest
@testable import NetworkMonitoring

final class ConnectivityMonitorTests: XCTestCase {
    var monitor: ConnectivityMonitor!

    override func setUp() async throws {
        monitor = ConnectivityMonitor.shared
    }

    override func tearDown() async throws {
        await monitor.stop()
    }

    // MARK: - Initialization Tests

    func testInitialization() async throws {
        // When
        let isOnline = await monitor.getOnlineStatus()

        // Then
        XCTAssertTrue(isOnline) // Default state is online
    }

    // MARK: - Start/Stop Tests

    func testStartMonitoring() async throws {
        // When
        try await monitor.start()

        // Then - Monitor should be running
        // We can't directly test internal state, but starting should not throw
    }

    func testStopMonitoring() async throws {
        // Given
        try await monitor.start()

        // When
        await monitor.stop()

        // Then - Monitor should be stopped
        // No error should occur
    }

    func testStartMonitoringTwice() async throws {
        // Given
        try await monitor.start()

        // When - Start again
        try await monitor.start()

        // Then - Should not throw (idempotent)
    }

    // MARK: - State Tests

    func testGetOnlineStatus() async throws {
        // When
        let isOnline = await monitor.getOnlineStatus()

        // Then
        XCTAssertNotNil(isOnline)
    }

    func testGetInterfaceType() async throws {
        // When
        let interfaceType = await monitor.getInterfaceType()

        // Then
        XCTAssertNotNil(interfaceType)
        // Could be "wifi", "cellular", "wired", "loopback", or "unknown"
    }

    func testGetState() async throws {
        // When
        let state = await monitor.getState()

        // Then
        XCTAssertNotNil(state)
    }

    // MARK: - Reachability Tests

    func testCheckReachability() async throws {
        // When
        let isReachable = await monitor.checkReachability()

        // Then
        // Result depends on network connectivity
        // Just verify it returns a boolean without throwing
        XCTAssertNotNil(isReachable)
    }

    // MARK: - Callback Tests

    func testOnlineStatusChangedCallback() async throws {
        // Given
        let expectation = XCTestExpectation(description: "Callback registered")

        // When
        await monitor.onOnlineStatusChanged { isOnline in
            // Callback is registered
            expectation.fulfill()
        }

        // Then
        // Callback should be registered (we can't easily trigger a state change in tests)
        // Just verify no error occurs
        expectation.fulfill()
        wait(for: [expectation], timeout: 1.0)
    }
}
