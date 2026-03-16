//
//  FooterRenderer.swift
//  Foundation Model Router
//
//  Displays routing signals and token count in the chat overlay footer.
//

import Foundation
import SwiftUI
import Models

/// Footer information for a routing decision
public struct FooterInfo {
    public let tier: ModelTier
    public let modelName: String
    public let signal: String
    public let tokenCount: Int
    public let compressionApplied: Bool

    public init(
        tier: ModelTier,
        modelName: String,
        signal: String,
        tokenCount: Int,
        compressionApplied: Bool = false
    ) {
        self.tier = tier
        self.modelName = modelName
        self.signal = signal
        self.tokenCount = tokenCount
        self.compressionApplied = compressionApplied
    }

    /// Create footer info from a routing decision
    public static func from(
        decision: RoutingDecision,
        modelName: String,
        tokenCount: Int
    ) -> FooterInfo {
        let tier = ModelTier(rawValue: decision.selectedTier) ?? .tier2
        return FooterInfo(
            tier: tier,
            modelName: modelName,
            signal: decision.dominantSignal.displayName,
            tokenCount: tokenCount
        )
    }

    /// Format for display
    public var displayText: String {
        var components: [String] = []

        // Tier and model name
        components.append("\(tier) (\(modelName))")

        // Signal
        components.append(signal)

        // Token count
        components.append("~\(tokenCount) tokens")

        // Join with em dash
        let formatted = components.joined(separator: " — ")

        // Add compression indicator if applicable
        if compressionApplied {
            return formatted + " · history compressed for \(modelName)"
        }

        return formatted
    }
}

/// Footer renderer for routing information
public struct FooterRendererView: View {
    let info: FooterInfo?

    public init(info: FooterInfo?) {
        self.info = info
    }

    public var body: some View {
        if let info = info {
            HStack(spacing: 4) {
                Text(info.displayText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        }
    }
}

/// Simple text-only footer renderer
public struct FooterTextView: View {
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        HStack {
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

// MARK: - Helper Extensions

extension ModelTier {
    /// Short display name for footer
    var shortName: String {
        switch self {
        case .tier1:
            return "Tier 1"
        case .tier2:
            return "Tier 2"
        case .tier3:
            return "Tier 3"
        case .tier4:
            return "Tier 4"
        }
    }

    /// Model name for footer
    var footerModelName: String {
        switch self {
        case .tier1:
            return "On-device"
        case .tier2:
            return "Haiku"
        case .tier3:
            return "Sonnet"
        case .tier4:
            return "Opus"
        }
    }
}
