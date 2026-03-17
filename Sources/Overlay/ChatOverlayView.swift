//
//  ChatOverlayView.swift
//  Foundation Model Router
//
//  Main chat overlay view with message list, input field, and routing footer.
//

import Foundation
import SwiftUI
import Models
@_exported import Memory

/// Main chat overlay view
public struct ChatOverlayView: View {
    @StateObject private var sessionManager = SessionManager()
    @StateObject private var errorPresenter = ErrorPresenter()
    @StateObject private var responseStreamer = ResponseStreamer()

    @State private var inputText: String = ""
    @State private var currentFooterInfo: FooterInfo?
    @State private var isProcessing: Bool = false
    @State private var showSettings: Bool = false
    @State private var showClearConfirmation: Bool = false
    @State private var verificationBanner: VerificationBanner?
    @State private var showVerificationBrowser = false
    @State private var showVerificationSettings = false
    private let verificationPrompt = InlineVerificationPrompt.shared

    // Callback for sending messages
    public var onSendMessage: ((String, SessionManager) async -> Void)?

    // Callback for window dismissal
    public var onDismiss: (() -> Void)?

    // Callback for opening settings
    public var onOpenSettings: (() -> Void)?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Header with title and settings button
            headerView

            Divider()

            // Config error banner (if present)
            if let configError = errorPresenter.configError {
                ErrorBannerView(error: configError) {
                    onOpenSettings?()
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            // Pre-dispatch error banner (if present)
            if let error = errorPresenter.currentError,
               error.style == .preDispatch {
                ErrorBannerView(error: error) {
                    errorPresenter.clearCurrentError()
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            // Verification banner (if pending verifications exist)
            if let banner = verificationBanner {
                VerificationBannerView(
                    banner: banner,
                    onReviewTapped: { showVerificationBrowser = true },
                    onQuickApprove: quickApproveVerification,
                    onQuickReject: quickRejectVerification,
                    onDismiss: { verificationBanner = nil }
                )
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            // Message list
            messageListView

            Divider()

            // Routing footer
            if let footerInfo = currentFooterInfo {
                FooterRendererView(info: footerInfo)
            }

            Divider()

            // Input area
            inputView
        }
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .onAppear {
            sessionManager.onWindowShown()
        }
        .onDisappear {
            sessionManager.onWindowHidden()
        }
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
        }
        .sheet(isPresented: $showVerificationBrowser) {
            VerificationBrowserView()
        }
        .sheet(isPresented: $showVerificationSettings) {
            VerificationSettingsView()
        }        .task {
            // Periodic verification check (every 5 minutes)
            while !Task.isCancelled {
                do {
                    // Check for pending verifications
                    if try await verificationPrompt.shouldShowPrompt() {
                        let banner = try await verificationPrompt.generateBanner()
                        await MainActor.run {
                            verificationBanner = banner
                        }
                    }
                    
                    // Wait 5 minutes before next check
                    try await Task.sleep(nanoseconds: 5 * 60 * 1_000_000_000)
                } catch {
                    // Task cancelled or error occurred
                    break
                }
            }
        }

    }

    // MARK: - Header View

    private var headerView: some View {
        HStack {
            Text("Foundation Model Router")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)

            Spacer()

            // Verification settings button
            Button {
                showVerificationSettings = true
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("Verification Settings")

            // Settings button
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Message List View

    private var messageListView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    // Session resume prompt
                    if sessionManager.isTimedOut && !sessionManager.savedSessions.isEmpty {
                        sessionResumePrompt
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                    }

                    // Messages
                    ForEach(sessionManager.currentSession.messages) { message in
                        MessageRowView(
                            message: message,
                            error: message.error != nil ? errorPresenter.currentError : nil
                        )
                        .id(message.id)
                        .padding(.horizontal, 12)
                    }

                    // Streaming message (if active)
                    if responseStreamer.isStreaming {
                        MessageRowView(
                            message: ChatMessage(
                                role: .assistant,
                                content: responseStreamer.currentText
                            ),
                            isStreaming: true
                        )
                        .id("streaming")
                        .padding(.horizontal, 12)
                    }

                    // Mid-stream error (if present)
                    if let error = errorPresenter.currentError,
                       error.style == .midStream {
                        ErrorBadgeView(error: error)
                            .padding(.horizontal, 12)
                    }
                }
                .padding(.vertical, 8)
            }
            .onChange(of: sessionManager.currentSession.messages.count) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: responseStreamer.currentText) { _, _ in
                scrollToBottom(proxy: proxy)
            }
        }
    }

    // MARK: - Session Resume Prompt

    private var sessionResumePrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Resume session from \(formattedDate(sessionManager.savedSessions[0].lastActivityAt))?")
                .font(.system(size: 13, weight: .medium))

            HStack(spacing: 8) {
                Button("Resume") {
                    sessionManager.resumeSession(sessionManager.savedSessions[0])
                }
                .buttonStyle(.borderedProminent)

                Button("New Session") {
                    sessionManager.clearSession()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(Color.blue.opacity(0.1))
        .cornerRadius(8)
    }

    // MARK: - Input View

    private var inputView: some View {
        VStack(spacing: 0) {
            // Clear confirmation
            if showClearConfirmation {
                HStack {
                    Text("Clear message history?")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)

                    Spacer()

                    Button("Cancel") {
                        showClearConfirmation = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))

                    Button("Clear") {
                        sessionManager.clearSession()
                        showClearConfirmation = false
                        errorPresenter.clearAll()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.red)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.1))
            }

            // Input field
            HStack(alignment: .bottom, spacing: 8) {
                MultilineTextField(
                    text: $inputText,
                    placeholder: "Ask me anything...",
                    minHeight: 40,
                    maxHeight: 160,
                    onSubmit: {
                        handleSend()
                    },
                    onClear: {
                        showClearConfirmation = true
                    },
                    onEscape: {
                        onDismiss?()
                    }
                )
                .disabled(isProcessing)

                // Send button
                Button {
                    handleSend()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(inputText.isEmpty ? .secondary : .blue)
                }
                .buttonStyle(.plain)
                .disabled(inputText.isEmpty || isProcessing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    // MARK: - Actions

    private func handleSend() {
        let message = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }

        // Clear input
        inputText = ""

        // Clear previous errors
        errorPresenter.clearCurrentError()

        // Check hard limits
        let (exceeded, reason) = sessionManager.hasReachedHardLimits()
        if exceeded {
            errorPresenter.presentError(
                style: .preDispatch,
                title: "Session Limit Reached",
                message: reason ?? "Start a new session to continue",
                actionTitle: "New Session"
            ) {
                sessionManager.clearSession()
            }
            return
        }

        // Add user message
        sessionManager.addUserMessage(message)

        // Send message
        isProcessing = true
        Task {
            await onSendMessage?(message, sessionManager)
            isProcessing = false
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        if responseStreamer.isStreaming {
            proxy.scrollTo("streaming", anchor: .bottom)
        } else if let lastMessage = sessionManager.currentSession.messages.last {
            proxy.scrollTo(lastMessage.id, anchor: .bottom)
        }
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    // MARK: - Verification Helpers

    private func quickApproveVerification(_ relationshipId: String) {
        Task {
            do {
                try await VerificationManager.shared.approveRelationship(
                    id: relationshipId,
                    note: "Quick approved from chat"
                )
                
                // Refresh banner on main thread
                let banner = try await verificationPrompt.generateBanner()
                await MainActor.run {
                    verificationBanner = banner
                }
            } catch {
                print("Failed to approve relationship: \(error)")
            }
        }
    }

    private func quickRejectVerification(_ relationshipId: String) {
        Task {
            do {
                try await VerificationManager.shared.rejectRelationship(
                    id: relationshipId,
                    note: "Quick rejected from chat"
                )
                
                // Refresh banner on main thread
                let banner = try await verificationPrompt.generateBanner()
                await MainActor.run {
                    verificationBanner = banner
                }
            } catch {
                print("Failed to reject relationship: \(error)")
            }
        }
    }
}

// MARK: - Message Row View

struct MessageRowView: View {
    let message: ChatMessage
    let error: PresentedError?
    let isStreaming: Bool

    init(message: ChatMessage, error: PresentedError? = nil, isStreaming: Bool = false) {
        self.message = message
        self.error = error
        self.isStreaming = isStreaming
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // Role badge
            roleBadge

            VStack(alignment: .leading, spacing: 4) {
                // Message content
                MarkdownTextView(text: message.content)
                    .textSelection(.enabled)

                // Model attribution
                if let attribution = message.modelAttribution {
                    Text("via \(attribution)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                // Routing decision
                if let decision = message.routingDecisionSummary {
                    Text(decision)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                // Streaming indicator
                if isStreaming {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.5)
                            .frame(width: 12, height: 12)
                        Text("Streaming...")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }

                // Error badge
                if let error = error {
                    ErrorBadgeView(error: error)
                        .padding(.top, 4)
                }
            }
        }
    }

    private var roleBadge: some View {
        Text(message.role == .user ? "U" : "A")
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(.white)
            .frame(width: 24, height: 24)
            .background(message.role == .user ? Color.blue : Color.gray)
            .clipShape(Circle())
    }
}

// MARK: - Multiline Text Field

struct MultilineTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let minHeight: CGFloat
    let maxHeight: CGFloat
    let onSubmit: () -> Void
    let onClear: () -> Void
    let onEscape: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .labelColor
        textView.backgroundColor = .clear
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false

        scrollView.documentView = textView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if textView.string != text {
            textView.string = text
        }

        // Update height constraint
        let contentHeight = textView.attributedString().boundingRect(
            with: NSSize(width: textView.frame.width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height

        let targetHeight = min(max(contentHeight + 10, minHeight), maxHeight)
        scrollView.frame.size.height = targetHeight
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        let parent: MultilineTextField

        init(_ parent: MultilineTextField) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // Enter to send (without modifiers)
            if commandSelector == #selector(NSTextView.insertNewline(_:)) {
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if !flags.contains(.shift) {
                    parent.onSubmit()
                    return true
                }
            }

            // Cmd+K to clear
            if commandSelector == #selector(NSTextView.cancelOperation(_:)) {
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if flags.contains(.command) {
                    parent.onClear()
                    return true
                }
            }

            // Escape to dismiss
            if commandSelector == #selector(NSTextView.cancelOperation(_:)) {
                parent.onEscape()
                return true
            }

            return false
        }
    }
}

// MARK: - Markdown Text View

struct MarkdownTextView: View {
    let text: String

    var body: some View {
        // Simple markdown rendering
        // TODO: Add proper syntax highlighting for code blocks
        Text(parseMarkdown(text))
            .font(.system(size: 13))
            .foregroundColor(.primary)
            .textSelection(.enabled)
    }

    private func parseMarkdown(_ text: String) -> AttributedString {
        // Basic markdown parsing
        // This is a placeholder - in production, use a proper markdown parser
        var attributedString = AttributedString(text)

        // Code blocks (```...```)
        // Links ([text](url))
        // Bold (**text**)
        // Italic (*text*)

        // For now, return plain text
        return attributedString
    }
}

// MARK: - Visual Effect View

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }

}
