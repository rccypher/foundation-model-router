//
//  AppDelegate.swift
//  Foundation Model Router
//
//  macOS app lifecycle management: launch, foreground/background, termination.
//  Implements FR-440-443: App initialization, lifecycle hooks, session persistence.
//

import AppKit
import Foundation
import NetworkMonitoring

/// macOS application delegate
/// Handles app lifecycle: launch, activation, termination
@MainActor
public class AppDelegate: NSObject, NSApplicationDelegate {
    // MARK: - Private State

    private var isInitialized = false
    private var windowFrameKey = "windowFrameRect"

    // MARK: - App Launch

    /// Called when app finishes launching
    /// FR-441: Initialize MemoryStore, ConnectivityMonitor, pre-warm overlay
    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard !isInitialized else { return }
        isInitialized = true

        // Step 1: Restore window position from UserDefaults
        restoreWindowPosition()

        // Step 2: Initialize MemoryStore (lazy, non-blocking)
        Task {
            // PLACEHOLDER: MemoryStore initialization
            // When MemoryStore is available:
            // _ = await MemoryStore.shared
        }

        // Step 3: Initialize ConnectivityMonitor
        Task {
            do {
                try await ConnectivityMonitor.shared.start()
            } catch {
                print("Failed to start ConnectivityMonitor: \(error)")
            }
        }

        // Step 4: Pre-warm overlay window (non-blocking)
        Task {
            // PLACEHOLDER: Overlay window pre-warming
            // When OverlayWindowController is available:
            // _ = OverlayWindowController.shared
        }

        // Step 5: Check for pending offline queue queries
        Task {
            let isOnline = await ConnectivityMonitor.shared.getOnlineStatus()
            if isOnline {
                do {
                    try await OfflineQueueManager.shared.dispatchPending()
                } catch {
                    print("Failed to dispatch pending offline queries: \(error)")
                }
            }
        }
    }

    // MARK: - Foreground/Background

    /// Called when app will resign active (goes to background)
    /// FR-442: Pause async tasks, save session
    public func applicationWillResignActive(_ notification: Notification) {
        // Pause async tasks
        Task {
            // PLACEHOLDER: Pause tasks when implemented
            // - Pause memory retrieval background tasks
            // - Pause email sync scheduler
        }

        // Save current session to MemoryStore
        Task {
            // PLACEHOLDER: SessionStore persistence
            // When SessionStore is available:
            // try? await SessionStore.shared.clear()
        }

        // Save window position
        saveWindowPosition()
    }

    /// Called when app becomes active (foreground)
    /// FR-442: Resume async tasks
    public func applicationDidBecomeActive(_ notification: Notification) {
        // Resume async tasks
        Task {
            // PLACEHOLDER: Resume tasks when implemented
            // - Resume memory retrieval background tasks
            // - Resume email sync scheduler
        }

        // Check connectivity and dispatch pending queries
        Task {
            let isOnline = await ConnectivityMonitor.shared.getOnlineStatus()
            if isOnline {
                try? await OfflineQueueManager.shared.dispatchPending()
            }
        }
    }

    // MARK: - Termination

    /// Called when app should terminate
    /// FR-443: Save session state, compact MemoryStore
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Save session state asynchronously
        Task {
            // Save window position
            saveWindowPosition()

            // Save current session to MemoryStore
            // PLACEHOLDER: SessionStore persistence
            // When SessionStore is available:
            // try? await SessionStore.shared.clear()

            // Compact MemoryStore (optional)
            // PLACEHOLDER: MemoryStore compaction
            // When MemoryStore is available:
            // try? await MemoryStore.shared.compact()

            // Save UserDefaults
            UserDefaults.standard.synchronize()

            // Reply that termination can proceed
            DispatchQueue.main.async {
                sender.reply(toApplicationShouldTerminate: true)
            }
        }

        return .terminateLater
    }

    /// Called when last window closed
    /// FR-443: Close app when overlay window is closed
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    // MARK: - Window Position Management

    /// Restore window position from UserDefaults
    private func restoreWindowPosition() {
        guard let frameString = UserDefaults.standard.string(forKey: windowFrameKey) else {
            return
        }

        // PLACEHOLDER: Restore NSPanel frame when OverlayWindowController is available
        // Example:
        // if let frame = NSRectFromString(frameString) {
        //     OverlayWindowController.shared.window?.setFrame(frame, display: true)
        // }
    }

    /// Save window position to UserDefaults
    private func saveWindowPosition() {
        // PLACEHOLDER: Save NSPanel frame when OverlayWindowController is available
        // Example:
        // if let frame = OverlayWindowController.shared.window?.frame {
        //     let frameString = NSStringFromRect(frame)
        //     UserDefaults.standard.set(frameString, forKey: windowFrameKey)
        // }
    }
}

// MARK: - App Entry Point

/// SwiftUI App entry point
@main
@MainActor
struct FoundationModelRouterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // PLACEHOLDER: Main window scene
        // When UI is implemented, this will show the overlay window
        // For now, return empty scene (app runs in background)
        WindowGroup {
            EmptyView()
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            // Command menu customization
            CommandGroup(replacing: .newItem) { }
        }
    }
}

// MARK: - Empty View

#if canImport(SwiftUI)
import SwiftUI

private struct EmptyView: View {
    var body: some View {
        Text("Foundation Model Router")
            .frame(width: 400, height: 300)
    }
}
#endif
