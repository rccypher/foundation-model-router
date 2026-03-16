//
//  ErrorPresenter.swift
//  Foundation Model Router
//
//  Handles inline error presentation with no modals.
//

import Foundation
import SwiftUI
import Models

/// Error presentation style
public enum ErrorStyle {
    case midStream      // Append badge after last token
    case preDispatch    // Banner above input field
    case config         // Persistent banner below input until resolved
}

/// Error context for presentation
public struct PresentedError: Identifiable, Equatable {
    public let id: UUID
    public let style: ErrorStyle
    public let icon: String
    public let title: String
    public let message: String
    public let actionTitle: String?
    public let actionHandler: (() -> Void)?
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        style: ErrorStyle,
        icon: String = "⚠️",
        title: String,
        message: String,
        actionTitle: String? = nil,
        actionHandler: (() -> Void)? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.style = style
        self.icon = icon
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.actionHandler = actionHandler
        self.timestamp = timestamp
    }

    public static func == (lhs: PresentedError, rhs: PresentedError) -> Bool {
        return lhs.id == rhs.id
    }
}

/// Error presenter that creates inline error presentations
@MainActor
public class ErrorPresenter: ObservableObject {
    @Published public private(set) var currentError: PresentedError?
    @Published public private(set) var configError: PresentedError?

    // Rate limit countdown
    @Published public private(set) var rateLimitRetrySeconds: Int = 0
    private var rateLimitTimer: Timer?

    // MARK: - Error Presentation

    /// Present an error from a ProviderError
    public func presentProviderError(_ error: ProviderError, style: ErrorStyle = .midStream) {
        switch error {
        case .apiError(let statusCode, let message):
            handleAPIError(statusCode: statusCode, message: message, style: style)

        case .missingCredentials(let provider):
            handleMissingCredentials(provider: provider)

        case .rateLimitExceeded:
            handleRateLimit()

        case .networkError(let underlying):
            presentNetworkError(underlying, style: style)

        case .providerUnavailable(let provider):
            presentError(
                style: style,
                title: "Provider Unavailable",
                message: "Provider '\(provider)' is not available on this system"
            )

        case .contextLengthExceeded:
            presentError(
                style: .preDispatch,
                title: "Context Too Large",
                message: "Message history exceeds model context window. Try clearing the session."
            )

        case .requestCancelled:
            // Don't show error for user-cancelled requests
            break

        case .invalidResponse:
            presentError(
                style: style,
                title: "Invalid Response",
                message: "Received invalid response from provider"
            )

        case .unknown(let underlying):
            presentError(
                style: style,
                title: "Unknown Error",
                message: underlying.localizedDescription
            )
        }
    }

    /// Present an error from ConfigurationError
    public func presentConfigurationError(_ error: ConfigurationError) {
        switch error {
        case .missingCredentials(let provider, let tiers):
            let tierList = tiers.map { "\($0)" }.joined(separator: ", ")
            configError = PresentedError(
                style: .config,
                title: "Missing API Key",
                message: "Add \(provider) API key in Settings to use: \(tierList)",
                actionTitle: "Open Settings"
            )

        case .invalidConfiguration(let message):
            configError = PresentedError(
                style: .config,
                title: "Configuration Error",
                message: message,
                actionTitle: "Open Settings"
            )

        case .keychainError(let message):
            configError = PresentedError(
                style: .config,
                title: "Keychain Error",
                message: message
            )
        }
    }

    /// Present a custom error
    public func presentError(
        style: ErrorStyle,
        icon: String = "⚠️",
        title: String,
        message: String,
        actionTitle: String? = nil,
        actionHandler: (() -> Void)? = nil
    ) {
        let error = PresentedError(
            style: style,
            icon: icon,
            title: title,
            message: message,
            actionTitle: actionTitle,
            actionHandler: actionHandler
        )

        if style == .config {
            configError = error
        } else {
            currentError = error
        }
    }

    /// Clear the current error (on next query)
    public func clearCurrentError() {
        currentError = nil
    }

    /// Clear config error (when resolved)
    public func clearConfigError() {
        configError = nil
    }

    /// Clear all errors
    public func clearAll() {
        currentError = nil
        configError = nil
        rateLimitRetrySeconds = 0
        rateLimitTimer?.invalidate()
        rateLimitTimer = nil
    }

    // MARK: - Specific Error Handlers

    private func handleAPIError(statusCode: Int, message: String, style: ErrorStyle) {
        switch statusCode {
        case 401:
            presentError(
                style: .config,
                title: "Authentication Failed",
                message: "Invalid API key. Check your settings.",
                actionTitle: "Open Settings"
            )

        case 429:
            handleRateLimit()

        case 500...599:
            presentError(
                style: style,
                title: "Server Error",
                message: "Provider error — response incomplete"
            )

        default:
            presentError(
                style: style,
                title: "API Error (\(statusCode))",
                message: message
            )
        }
    }

    private func handleMissingCredentials(provider: String) {
        configError = PresentedError(
            style: .config,
            title: "Missing API Key",
            message: "Add \(provider) API key in Settings",
            actionTitle: "Open Settings"
        )
    }

    private func handleRateLimit() {
        // Start countdown from 60 seconds
        rateLimitRetrySeconds = 60

        presentError(
            style: .midStream,
            title: "Rate Limited",
            message: "Retrying in \(rateLimitRetrySeconds)s"
        )

        // Start countdown timer
        rateLimitTimer?.invalidate()
        rateLimitTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self = self else {
                    timer.invalidate()
                    return
                }

                self.rateLimitRetrySeconds -= 1

                // Update message
                if self.rateLimitRetrySeconds > 0 {
                    self.currentError = PresentedError(
                        style: .midStream,
                        title: "Rate Limited",
                        message: "Retrying in \(self.rateLimitRetrySeconds)s"
                    )
                } else {
                    // Countdown complete
                    timer.invalidate()
                    self.rateLimitTimer = nil
                    self.currentError = nil
                }
            }
        }
    }

    private func presentNetworkError(_ error: Error, style: ErrorStyle) {
        presentError(
            style: style,
            icon: "📡",
            title: "Network Error",
            message: "No internet connection. Check your network settings.",
            actionTitle: "Retry"
        )
    }

    /// Present offline state
    public func presentOffline() {
        presentError(
            style: .preDispatch,
            icon: "⚠️",
            title: "No Internet",
            message: "Queue for later or use Tier 1 (on-device) now",
            actionTitle: "Use Tier 1"
        )
    }
}

// MARK: - SwiftUI Views

/// Error badge view for inline errors
public struct ErrorBadgeView: View {
    let error: PresentedError

    public init(error: PresentedError) {
        self.error = error
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(error.icon)
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 4) {
                Text(error.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.red.opacity(0.85))

                Text(error.message)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.red.opacity(0.85))

                if let actionTitle = error.actionTitle {
                    Button(actionTitle) {
                        error.actionHandler?()
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.blue)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(8)
        .background(Color.red.opacity(0.1))
        .cornerRadius(6)
    }
}

/// Error banner view for pre-dispatch and config errors
public struct ErrorBannerView: View {
    let error: PresentedError
    let onDismiss: (() -> Void)?

    public init(error: PresentedError, onDismiss: (() -> Void)? = nil) {
        self.error = error
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(spacing: 8) {
            Text(error.icon)
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 2) {
                Text(error.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.red.opacity(0.85))

                Text(error.message)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.red.opacity(0.85))
            }

            Spacer()

            if let actionTitle = error.actionTitle {
                Button(actionTitle) {
                    error.actionHandler?()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.blue)
                .buttonStyle(.plain)
            }

            if onDismiss != nil, error.style != .config {
                Button {
                    onDismiss?()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(Color.red.opacity(0.1))
        .cornerRadius(6)
    }
}
