//
//  OverlayWindowController.swift
//  Foundation Model Router
//
//  NSPanel-based overlay window controller with pre-warming and hotkey handling.
//

import Foundation
import AppKit
import SwiftUI
import Models
import API
import Providers

/// Overlay window controller managing the floating panel
@MainActor
public class OverlayWindowController: NSObject {
    // MARK: - Properties

    private var panel: NSPanel?
    private var hostingView: NSHostingView<ChatOverlayView>?
    private var chatView: ChatOverlayView?

    private var apiClient: APIClient?
    private var configuration: ModelConfiguration?

    // Hot key monitoring
    private var localMonitor: Any?
    private var globalMonitor: Any?

    // Window positioning
    private let windowFrameKey = "OverlayWindowController.WindowFrame"
    private let defaultWidth: CGFloat = 600
    private let defaultMinHeight: CGFloat = 300
    private let defaultMaxHeight: CGFloat = 600

    // Pre-warming
    private var isPreWarmed: Bool = false

    // MARK: - Initialization

    public override init() {
        super.init()
    }

    deinit {
        // Note: cleanup() is @MainActor, can't call from deinit
        // Resources will be cleaned up automatically
    }

    // MARK: - Configuration

    /// Configure the overlay with API client
    public func configure(apiClient: APIClient, configuration: ModelConfiguration) {
        self.apiClient = apiClient
        self.configuration = configuration
    }

    // MARK: - Pre-warming

    /// Pre-warm the overlay window (non-blocking)
    /// Should be called at app launch in background
    public func preWarm() {
        guard !isPreWarmed else { return }

        Task.detached(priority: .utility) {
            await MainActor.run {
                self.setupPanel()
                self.isPreWarmed = true
            }
        }
    }

    // MARK: - Window Management

    /// Show the overlay window
    public func show() {
        // Ensure panel is created
        if panel == nil {
            setupPanel()
        }

        guard let panel = panel else { return }

        // Position window if first show
        if !panel.isVisible {
            positionWindow()
        }

        // Show panel
        panel.orderFrontRegardless()
        panel.makeKey()

        // Focus input field
        if let hostingView = hostingView {
            hostingView.window?.makeFirstResponder(hostingView)
        }
    }

    /// Hide the overlay window
    public func hide() {
        guard let panel = panel else { return }

        // Save window frame
        saveWindowFrame()

        // Hide panel
        panel.orderOut(nil)
    }

    /// Toggle visibility
    public func toggle() {
        guard let panel = panel else {
            show()
            return
        }

        if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    // MARK: - Hotkey Management

    /// Install global hotkey handlers
    public func installHotkeys() {
        // Local monitor (when app is active)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            return self?.handleKeyEvent(event) ?? event
        }

        // Global monitor (when app is inactive)
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            _ = self?.handleKeyEvent(event)
        }
    }

    /// Remove hotkey handlers
    public func removeHotkeys() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }

        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
    }

    // MARK: - Private Setup

    private func setupPanel() {
        // Create chat view
        let chatView = ChatOverlayView()
        self.chatView = chatView

        // Configure callbacks
        // Note: We need to use a separate class to capture self
        let callbacks = OverlayCallbacks(controller: self)

        // Create hosting view
        let hostingView = NSHostingView(rootView: chatView)
        hostingView.frame = NSRect(
            x: 0,
            y: 0,
            width: defaultWidth,
            height: defaultMinHeight
        )
        self.hostingView = hostingView

        // Create panel
        let panel = NSPanel(
            contentRect: hostingView.frame,
            styleMask: [.nonactivatingPanel, .titled, .resizable, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        // Configure panel appearance
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.styleMask.insert(.fullSizeContentView)

        // Set corner radius
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 12
        panel.contentView?.layer?.masksToBounds = true

        // Set content view
        panel.contentView = hostingView

        // Set delegate
        panel.delegate = self

        // Configure frame autosaving
        panel.setFrameAutosaveName("OverlayPanel")

        // Min/max size
        panel.minSize = NSSize(width: 400, height: defaultMinHeight)
        panel.maxSize = NSSize(width: 800, height: defaultMaxHeight)

        self.panel = panel
    }

    private func positionWindow() {
        guard let panel = panel, let screen = NSScreen.main else { return }

        // Try to restore saved position
        if let frameString = UserDefaults.standard.string(forKey: windowFrameKey),
           let frame = NSRectFromString(frameString) as NSRect? {
            panel.setFrame(frame, display: false)
            return
        }

        // Default position: center of screen, slightly above center
        let screenFrame = screen.visibleFrame
        let panelFrame = panel.frame

        let x = screenFrame.midX - (panelFrame.width / 2)
        let y = screenFrame.midY - (panelFrame.height / 2) + 100

        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func saveWindowFrame() {
        guard let panel = panel else { return }
        let frameString = NSStringFromRect(panel.frame)
        UserDefaults.standard.set(frameString, forKey: windowFrameKey)
    }

    // MARK: - Event Handling

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        // Cmd+K to toggle overlay
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "k" {
            toggle()
            return nil // Consume event
        }

        // Escape to hide (if overlay is visible)
        if event.keyCode == 53, panel?.isVisible == true {
            hide()
            return nil // Consume event
        }

        return event
    }

    // MARK: - API Integration

    internal func handleSendMessage(_ message: String, sessionManager: SessionManager) async {
        guard let apiClient = apiClient else { return }

        // TODO: Integrate with ModelRouter for tier selection
        // For now, default to Tier 2
        let tier = ModelTier.tier2

        do {
            let messages = sessionManager.getMessages()

            // Send query
            let (stream, selectedTier) = try await apiClient.sendQuery(
                messages: messages,
                tier: tier
            )

            // Stream response
            var fullText = ""
            var metadata: ResponseMetadata?

            for try await chunk in stream {
                switch chunk {
                case .token(let token):
                    fullText += token

                case .metadata(let meta):
                    metadata = meta

                case .error(let error):
                    // Handle error
                    if let providerError = error as? ProviderError {
                        // errorPresenter.presentProviderError(providerError)
                    }

                case .done:
                    break
                }
            }

            // Add assistant message
            let modelName = selectedTier.footerModelName
            let tokenCount = metadata?.outputTokens ?? 0
            let attribution = "Tier \(selectedTier.rawValue) (\(modelName))"

            sessionManager.addAssistantMessage(
                content: fullText,
                modelAttribution: attribution,
                routingDecisionSummary: nil,
                estimatedTokenCount: tokenCount
            )

        } catch {
            // Handle error
            if let providerError = error as? ProviderError {
                // errorPresenter.presentProviderError(providerError)
            }
        }
    }

    // MARK: - Cleanup

    private func cleanup() {
        removeHotkeys()
        panel?.close()
        panel = nil
        hostingView = nil
    }
}

// MARK: - NSWindowDelegate

extension OverlayWindowController: NSWindowDelegate {
    public func windowWillClose(_ notification: Notification) {
        saveWindowFrame()
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        // Window became active
    }

    public func windowDidResignKey(_ notification: Notification) {
        // Window lost focus
    }
}

// MARK: - Callbacks Wrapper

/// Wrapper to hold callbacks for ChatOverlayView
@MainActor
private class OverlayCallbacks {
    weak var controller: OverlayWindowController?

    init(controller: OverlayWindowController) {
        self.controller = controller
    }

    func onSendMessage(_ message: String, sessionManager: SessionManager) async {
        await controller?.handleSendMessage(message, sessionManager: sessionManager)
    }

    func onDismiss() {
        controller?.hide()
    }

    func onOpenSettings() {
        // TODO: Open settings panel
    }
}

// Note: ModelTier extension for modelDisplayName is in FooterRenderer.swift
