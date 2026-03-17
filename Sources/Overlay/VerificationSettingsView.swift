//
//  VerificationSettingsView.swift
//  Foundation Model Router
//
//  Settings panel for verification preferences.
//

import Foundation
import SwiftUI
import Models
import Models
@_exported import Memory
/// Settings panel for verification workflow preferences
public struct VerificationSettingsView: View {
    private let settingsManager = VerificationSettingsManager.shared
    @State private var settings: VerificationSettingsManager.VerificationSettings = VerificationSettingsManager.VerificationSettings()
    @State private var errorMessage: String?
    @State private var showingResetConfirmation = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView

            Divider()

            // Settings form
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Auto-Approve Threshold
                    settingSection(
                        title: "Auto-Approve Threshold",
                        description: "Automatically approve relationships above this confidence",
                        content: {
                            thresholdSlider(
                                value: $settings.autoApproveThreshold,
                                label: "Minimum confidence"
                            )
                        }
                    )

                    Divider()

                    // Auto-Reject Threshold
                    settingSection(
                        title: "Auto-Reject Threshold",
                        description: "Automatically reject relationships below this confidence",
                        content: {
                            thresholdSlider(
                                value: $settings.autoRejectThreshold,
                                label: "Maximum confidence to reject"
                            )
                        }
                    )

                    Divider()

                    // Inline Prompts Toggle
                    settingSection(
                        title: "Inline Verification Prompts",
                        description: "Show verification banner during chat",
                        content: {
                            Toggle(
                                "",
                                isOn: $settings.enableInlinePrompts
                            )
                            .toggleStyle(CheckboxToggleStyle())
                        }
                    )

                    Divider()

                    // Prompt Interval
                    settingSection(
                        title: "Prompt Check Interval",
                        description: "How often to check for pending verifications (minutes)",
                        content: {
                            HStack {
                                Stepper(
                                    "Every \(settings.promptIntervalMinutes) minutes",
                                    value: $settings.promptIntervalMinutes,
                                    in: 1...60,
                                    step: 1
                                )
                            }
                        }
                    )

                    Divider()

                    // Max Inline Items
                    settingSection(
                        title: "Quick Actions per Banner",
                        description: "Number of items to show in inline verification banner",
                        content: {
                            HStack {
                                Stepper(
                                    "Show \(settings.maxInlineItems) items",
                                    value: $settings.maxInlineItems,
                                    in: 1...10,
                                    step: 1
                                )
                            }
                        }
                    )

                    Spacer()

                    // Reset Button
                    Button(action: { showingResetConfirmation = true }) {
                        Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(10)
                            .background(Color.gray)
                            .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .confirmationDialog(
                        "Reset Settings?",
                        isPresented: $showingResetConfirmation,
                        actions: {
                            Button("Reset", role: .destructive) {
                                resetSettings()
                            }
                        },
                        message: {
                            Text("Are you sure you want to reset all verification settings to defaults?")
                        }
                    )

                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 11))
                            .foregroundColor(.red)
                            .padding(8)
                            .background(Color.red.opacity(0.1))
                            .cornerRadius(4)
                    }
                }
                .padding(16)
            }

            Divider()

            // Action buttons
            HStack(spacing: 12) {
                Button(action: loadSettings) {
                    Text("Cancel")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color(.controlBackgroundColor))
                        .cornerRadius(4)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: saveSettings) {
                    Text("Save Changes")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.accentColor)
                        .cornerRadius(4)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(12)
        }
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .onAppear {
            loadSettings()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Verification Settings")
                    .font(.system(size: 13, weight: .semibold))
                Text("Configure automatic approval thresholds")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .padding(12)
    }

    // MARK: - Setting Section

    private func settingSection<Content: View>(
        title: String,
        description: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.primary)

            Text(description)
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            content()
        }
    }

    // MARK: - Threshold Slider

    private func thresholdSlider(value: Binding<Double>, label: String) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                Spacer()

                Text(String(format: "%.0f%%", value.wrappedValue * 100))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.accentColor)
                    .frame(width: 40, alignment: .trailing)
            }

            Slider(value: value, in: 0...1, step: 0.05)
                .tint(.accentColor)
        }
    }

    // MARK: - Actions

    private func loadSettings() {
        Task {
            settings = await settingsManager.getSettings()
        }
    }

    private func saveSettings() {
        Task {
            do {
                try await settingsManager.updateSettings(settings)
                await MainActor.run {
                    errorMessage = nil
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to save settings: \(error.localizedDescription)"
                }
            }
        }
    }

    private func resetSettings() {
        Task {
            await settingsManager.resetToDefaults()
            await MainActor.run {
                loadSettings()
                errorMessage = "Settings reset to defaults"
            }
        }
    }
}

// MARK: - Checkbox Toggle Style

struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            Button(action: { configuration.isOn.toggle() }) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(configuration.isOn ? .accentColor : .secondary)
            }
            .buttonStyle(PlainButtonStyle())

            configuration.label
        }
    }
}

// MARK: - Preview

#if DEBUG
struct VerificationSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        VerificationSettingsView()
            .frame(width: 400, height: 600)
    }
}
#endif
