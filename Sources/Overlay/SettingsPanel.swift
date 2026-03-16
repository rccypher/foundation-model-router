//
//  SettingsPanel.swift
//  Foundation Model Router
//
//  Settings panel with tab structure for all configuration options.
//

import Foundation
import SwiftUI
import Models

/// Settings tab identifier
public enum SettingsTab: String, CaseIterable, Identifiable {
    case providers = "Providers"
    case routing = "Routing"
    case session = "Session"
    case overlay = "Overlay"
    case memory = "Memory"
    case email = "Email"
    case advanced = "Advanced"

    public var id: String { self.rawValue }

    public var icon: String {
        switch self {
        case .providers:
            return "key.fill"
        case .routing:
            return "arrow.triangle.branch"
        case .session:
            return "bubble.left.and.bubble.right.fill"
        case .overlay:
            return "rectangle.on.rectangle"
        case .memory:
            return "brain.head.profile"
        case .email:
            return "envelope.fill"
        case .advanced:
            return "gearshape.2.fill"
        }
    }
}

/// Main settings panel view
public struct SettingsPanel: View {
    @State private var selectedTab: SettingsTab = .providers
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationTitle("Settings")
            .frame(minWidth: 180)
        } detail: {
            Group {
                switch selectedTab {
                case .providers:
                    ProvidersSettingsView()
                case .routing:
                    RoutingSettingsView()
                case .session:
                    SessionSettingsView()
                case .overlay:
                    OverlaySettingsView()
                case .memory:
                    MemorySettingsView()
                case .email:
                    EmailSettingsView()
                case .advanced:
                    AdvancedSettingsView()
                }
            }
            .frame(minWidth: 500, minHeight: 400)
        }
        .frame(width: 800, height: 600)
    }
}

// MARK: - Providers Tab

struct ProvidersSettingsView: View {
    @State private var anthropicAPIKey: String = ""
    @State private var openAIAPIKey: String = ""

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Anthropic API Key")
                        .font(.headline)
                    SecureField("sk-ant-...", text: $anthropicAPIKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))

                    Text("Required for Tier 2 (Haiku), Tier 3 (Sonnet), Tier 4 (Opus)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OpenAI API Key (Optional)")
                        .font(.headline)
                    SecureField("sk-...", text: $openAIAPIKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))

                    Text("Optional fallback provider")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                Text("API keys are stored securely in macOS Keychain")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Providers")
        .onAppear {
            loadAPIKeys()
        }
        .onChange(of: anthropicAPIKey) { _, newValue in
            saveAPIKey(newValue, for: "Anthropic")
        }
        .onChange(of: openAIAPIKey) { _, newValue in
            saveAPIKey(newValue, for: "OpenAI")
        }
    }

    private func loadAPIKeys() {
        // TODO: Load from Keychain
    }

    private func saveAPIKey(_ key: String, for provider: String) {
        // TODO: Save to Keychain
    }
}

// MARK: - Routing Tab

struct RoutingSettingsView: View {
    @State private var tier1Weight: Double = 1.0
    @State private var tier2Weight: Double = 1.0
    @State private var tier3Weight: Double = 1.0
    @State private var tier4Weight: Double = 0.5

    var body: some View {
        Form {
            Section {
                Text("Adjust tier selection sensitivity")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Tier Weights") {
                VStack(alignment: .leading, spacing: 12) {
                    tierWeightSlider(tier: .tier1, weight: $tier1Weight)
                    tierWeightSlider(tier: .tier2, weight: $tier2Weight)
                    tierWeightSlider(tier: .tier3, weight: $tier3Weight)
                    tierWeightSlider(tier: .tier4, weight: $tier4Weight)
                }
            }

            Section {
                Text("Higher weights make the router more likely to select that tier")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Routing")
    }

    @ViewBuilder
    private func tierWeightSlider(tier: ModelTier, weight: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(tier)")
                    .font(.subheadline)
                Spacer()
                Text(String(format: "%.1fx", weight.wrappedValue))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            Slider(value: weight, in: 0.1...2.0, step: 0.1)
        }
    }
}

// MARK: - Session Tab

struct SessionSettingsView: View {
    @State private var timeoutDuration: SessionTimeout = .thirtyMinutes
    @State private var crossSessionEnabled: Bool = true

    var body: some View {
        Form {
            Section("Timeout") {
                Picker("Timeout after", selection: $timeoutDuration) {
                    ForEach(SessionTimeout.allCases) { timeout in
                        Text(timeout.displayName).tag(timeout)
                    }
                }

                Text("Session times out after this duration of window-hidden inactivity")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("History") {
                Toggle("Resume sessions", isOn: $crossSessionEnabled)

                Text("Show \"Resume session?\" prompt on overlay reopen")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Limits") {
                HStack {
                    Text("Max turns per session:")
                    Spacer()
                    Text("\(SessionManager.maxTurns)")
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Max tokens per session:")
                    Spacer()
                    Text("\(SessionManager.maxTokens)")
                        .foregroundColor(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Session")
    }
}

// MARK: - Overlay Tab

struct OverlaySettingsView: View {
    @State private var hotkeyString: String = "⌘K"
    @State private var windowOpacity: Double = 0.95

    var body: some View {
        Form {
            Section("Hotkey") {
                HStack {
                    Text("Global hotkey:")
                    Spacer()
                    Text(hotkeyString)
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.2))
                        .cornerRadius(4)
                }

                Button("Record New Hotkey...") {
                    // TODO: Show hotkey recorder
                }
            }

            Section("Appearance") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Window opacity:")
                        Spacer()
                        Text("\(Int(windowOpacity * 100))%")
                            .foregroundColor(.secondary)
                    }

                    Slider(value: $windowOpacity, in: 0.7...1.0, step: 0.05)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Overlay")
    }
}

// MARK: - Memory Tab

struct MemorySettingsView: View {
    var body: some View {
        Form {
            Section("Memory Store") {
                Button("Browse Memories...") {
                    // TODO: Open memory browser
                }

                Button("Export Memories...") {
                    // TODO: Open export dialog
                }
            }

            Section("Backup") {
                Button("Open Backup Folder...") {
                    // TODO: Open backup folder
                }

                Button("Export Backup Now") {
                    // TODO: Export backup
                }
            }

            Section {
                Text("Memory store is encrypted and backed up daily")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Memory")
    }
}

// MARK: - Email Tab

struct EmailSettingsView: View {
    @State private var isConnected: Bool = false
    @State private var syncFrequency: Int = 15
    @State private var lookbackDays: Int = 180

    var body: some View {
        Form {
            Section("Gmail Connection") {
                if isConnected {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Connected to Gmail")
                        Spacer()
                        Button("Disconnect") {
                            isConnected = false
                        }
                    }
                } else {
                    Button("Connect Gmail...") {
                        // TODO: Start OAuth flow
                        isConnected = true
                    }
                }
            }

            if isConnected {
                Section("Sync Settings") {
                    Picker("Sync frequency", selection: $syncFrequency) {
                        Text("Every 5 minutes").tag(5)
                        Text("Every 15 minutes").tag(15)
                        Text("Every 30 minutes").tag(30)
                        Text("Every hour").tag(60)
                    }

                    Picker("History lookback", selection: $lookbackDays) {
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                        Text("180 days").tag(180)
                        Text("365 days").tag(365)
                    }
                }

                Section("Smart Archive") {
                    Toggle("Enable Smart Archive", isOn: .constant(true))

                    Text("Automatically classify and archive disposable emails")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Email")
    }
}

// MARK: - Advanced Tab

struct AdvancedSettingsView: View {
    @State private var loggingLevel: Int = 2
    @State private var showAdvanced: Bool = false

    var body: some View {
        Form {
            Section("Logging") {
                Picker("Logging level", selection: $loggingLevel) {
                    Text("Off").tag(0)
                    Text("Error").tag(1)
                    Text("Warning").tag(2)
                    Text("Info").tag(3)
                    Text("Debug").tag(4)
                }

                Button("Export Diagnostics...") {
                    // TODO: Export diagnostics
                }
            }

            Section("Developer") {
                Toggle("Show advanced options", isOn: $showAdvanced)

                if showAdvanced {
                    Button("Clear Provider Cache") {
                        // TODO: Clear cache
                    }

                    Button("Reset All Settings") {
                        // TODO: Reset settings
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Advanced")
    }
}
