//
//  MockConnectivityMonitor.swift
//  Foundation Model Router Tests
//
//  Mock connectivity monitor for testing network state transitions
//

import Foundation
import Combine

/// Mock connectivity monitor for testing offline/online scenarios
public final class MockConnectivityMonitor: @unchecked Sendable {
    public enum NetworkState: Equatable, Sendable {
        case offline
        case online
        case cellular
        case wifi
    }

    // Published state for observation
    private let stateSubject = CurrentValueSubject<NetworkState, Never>(.online)
    public var statePublisher: AnyPublisher<NetworkState, Never> {
        stateSubject.eraseToAnyPublisher()
    }

    // Current state
    public var currentState: NetworkState {
        stateSubject.value
    }

    // Call tracking
    public private(set) var checkReachabilityCalled = false
    public private(set) var startMonitoringCalled = false
    public private(set) var stopMonitoringCalled = false

    public init(initialState: NetworkState = .online) {
        stateSubject.send(initialState)
    }

    // MARK: - State Simulation

    /// Simulate going offline
    public func simulateOffline() {
        stateSubject.send(.offline)
    }

    /// Simulate coming online (WiFi)
    public func simulateOnline() {
        stateSubject.send(.wifi)
    }

    /// Simulate cellular connection
    public func simulateCellular() {
        stateSubject.send(.cellular)
    }

    /// Simulate rapid state transitions (flaky connection)
    public func simulateFlaky(transitions: Int = 5, interval: TimeInterval = 0.1) async {
        for i in 0..<transitions {
            if i % 2 == 0 {
                stateSubject.send(.offline)
            } else {
                stateSubject.send(.wifi)
            }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }

    // MARK: - Monitoring Control

    public func startMonitoring() {
        startMonitoringCalled = true
    }

    public func stopMonitoring() {
        stopMonitoringCalled = true
    }

    public func checkReachability() async -> Bool {
        checkReachabilityCalled = true
        return currentState != .offline
    }

    // MARK: - Test Helpers

    public func reset() {
        checkReachabilityCalled = false
        startMonitoringCalled = false
        stopMonitoringCalled = false
        stateSubject.send(.online)
    }
}
