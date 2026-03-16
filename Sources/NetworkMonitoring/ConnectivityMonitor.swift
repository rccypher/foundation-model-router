//
//  ConnectivityMonitor.swift
//  Foundation Model Router
//
//  Real-time network connectivity monitoring via NWPathMonitor.
//  Implements FR-410-413: Connectivity states, interface detection, reachability checks.
//

import Foundation
import Network

/// Network connectivity states
public enum ConnectivityState: Sendable, Equatable {
    case online
    case offline
    case requiresConnection // Lossy/limited connectivity
}

/// Real-time network connectivity monitor
public actor ConnectivityMonitor {
    // MARK: - Published State

    public private(set) var isOnline: Bool = true
    public private(set) var interfaceType: String = "unknown"
    public private(set) var currentState: ConnectivityState = .online

    // MARK: - Private State

    private var monitor: NWPathMonitor?
    private let monitorQueue: DispatchQueue
    private var isMonitoring = false

    // Callbacks
    private var onlineStatusChangedCallback: ((Bool) -> Void)?

    // MARK: - Singleton

    public static let shared = ConnectivityMonitor()

    private init() {
        self.monitorQueue = DispatchQueue(label: "network-monitor", qos: .utility)
    }

    // MARK: - Lifecycle

    /// Start monitoring network connectivity
    /// FR-411: Use NWPathMonitor on dedicated queue
    public func start() throws {
        guard !isMonitoring else { return }

        let pathMonitor = NWPathMonitor()
        self.monitor = pathMonitor

        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task {
                await self?.handlePathUpdate(path)
            }
        }

        pathMonitor.start(queue: monitorQueue)
        isMonitoring = true
    }

    /// Stop monitoring
    public func stop() {
        monitor?.cancel()
        monitor = nil
        isMonitoring = false
    }

    // MARK: - Status Callback

    /// Register callback for online status changes
    /// FR-412: Trigger UI updates on main thread
    public func onOnlineStatusChanged(_ callback: @escaping (Bool) -> Void) {
        self.onlineStatusChangedCallback = callback
    }

    // MARK: - Reachability Check

    /// Check network reachability by ping
    /// FR-413: Ping connectivity endpoint (timeout 3s)
    public func checkReachability() async -> Bool {
        // Use ping to check connectivity to Cloudflare DNS (1.1.1.1)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/ping")
        process.arguments = ["-c", "1", "-W", "3000", "1.1.1.1"] // 1 packet, 3s timeout

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    // MARK: - Private Helpers

    private func handlePathUpdate(_ path: NWPath) {
        let previousOnlineState = isOnline

        // Update connectivity state
        switch path.status {
        case .satisfied:
            currentState = .online
            isOnline = true
        case .unsatisfied:
            currentState = .offline
            isOnline = false
        case .requiresConnection:
            currentState = .requiresConnection
            isOnline = false // Treat lossy as offline for safety
        @unknown default:
            currentState = .offline
            isOnline = false
        }

        // Update interface type
        updateInterfaceType(path)

        // Dispatch callback on main thread if state changed
        if isOnline != previousOnlineState {
            let newState = isOnline
            DispatchQueue.main.async { [weak self] in
                Task {
                    let callback = await self?.onlineStatusChangedCallback
                    callback?(newState)
                }
            }
        }
    }

    private func updateInterfaceType(_ path: NWPath) {
        if path.usesInterfaceType(.wifi) {
            interfaceType = "wifi"
        } else if path.usesInterfaceType(.cellular) {
            interfaceType = "cellular"
        } else if path.usesInterfaceType(.wiredEthernet) {
            interfaceType = "wired"
        } else if path.usesInterfaceType(.loopback) {
            interfaceType = "loopback"
        } else {
            interfaceType = "unknown"
        }
    }

    // MARK: - Public Accessors

    /// Get current online status
    public func getOnlineStatus() -> Bool {
        return isOnline
    }

    /// Get current interface type
    public func getInterfaceType() -> String {
        return interfaceType
    }

    /// Get current state
    public func getState() -> ConnectivityState {
        return currentState
    }
}
