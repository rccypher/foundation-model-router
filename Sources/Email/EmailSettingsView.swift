//
//  EmailSettingsView.swift
//  Foundation Model Router
//
//  SwiftUI Settings panel for email configuration.
//  Implements FR-350-351.
//

import SwiftUI
import Memory

// MARK: - Email Settings View

/// Main settings view for Gmail integration
public struct EmailSettingsView: View {
    @StateObject private var viewModel: EmailSettingsViewModel

    public init(viewModel: EmailSettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 20) {
            // Header
            headerSection

            Divider()

            // Connection status
            connectionSection

            Divider()

            // Sync controls (only shown if connected)
            if viewModel.isConnected {
                syncControlsSection

                Divider()

                // Statistics
                statisticsSection

                Divider()

                // Advanced options
                advancedSection
            }

            Spacer()
        }
        .padding()
        .frame(minWidth: 500, minHeight: 600)
        .onAppear {
            Task {
                await viewModel.checkConnectionStatus()
            }
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(spacing: 8) {
            Text("Gmail Integration")
                .font(.title)
                .fontWeight(.bold)

            Text("Automatically extract memories from your emails")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connection")
                .font(.headline)

            HStack {
                Image(systemName: viewModel.isConnected ? "checkmark.circle.fill" : "xmark.circle")
                    .foregroundColor(viewModel.isConnected ? .green : .red)

                if viewModel.isConnected {
                    if let email = viewModel.userEmail {
                        Text("Connected as \(email)")
                            .font(.body)
                    } else {
                        Text("Connected")
                            .font(.body)
                    }

                    Spacer()

                    Button("Disconnect") {
                        Task {
                            await viewModel.disconnectGmail()
                        }
                    }
                    .buttonStyle(.bordered)
                    .foregroundColor(.red)
                } else {
                    Text("Not connected")
                        .font(.body)

                    Spacer()

                    Button("Connect Gmail") {
                        Task {
                            await viewModel.connectGmail()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isConnecting)
                }
            }

            if viewModel.isConnecting {
                ProgressView("Connecting to Gmail...")
                    .progressViewStyle(.linear)
            }

            if let error = viewModel.connectionError {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
    }

    private var syncControlsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sync Settings")
                .font(.headline)

            // Sync frequency picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Sync Frequency")
                    .font(.subheadline)

                Picker("", selection: $viewModel.syncFrequency) {
                    Text("Never").tag(0)
                    Text("On-demand only").tag(-1)
                    Text("Every 15 minutes").tag(15)
                    Text("Every 30 minutes").tag(30)
                    Text("Every hour").tag(60)
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 200)
                .onChange(of: viewModel.syncFrequency) { oldValue, newValue in
                    Task {
                        await viewModel.updateSyncFrequency(newValue)
                    }
                }
            }

            // History lookback slider
            VStack(alignment: .leading, spacing: 8) {
                Text("History Lookback: \(viewModel.historyLookback) days")
                    .font(.subheadline)

                Slider(value: Binding(
                    get: { Double(viewModel.historyLookback) },
                    set: { viewModel.historyLookback = Int($0) }
                ), in: 7...365, step: 1)
                .onChange(of: viewModel.historyLookback) { oldValue, newValue in
                    Task {
                        await viewModel.updateHistoryLookback(newValue)
                    }
                }

                Text("Fetch emails from the last \(viewModel.historyLookback) days")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Manual sync button
            HStack {
                Button(action: {
                    Task {
                        await viewModel.syncNow()
                    }
                }) {
                    HStack {
                        if viewModel.isSyncing {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text("Sync Now")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isSyncing)

                Spacer()

                if viewModel.isSyncing {
                    Text(viewModel.syncStateDescription)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
    }

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Statistics")
                .font(.headline)

            if viewModel.lastSyncTime != nil {
                HStack {
                    Text("Last synced:")
                        .font(.subheadline)
                    Spacer()
                    Text(viewModel.lastSyncTimeFormatted)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                if let result = viewModel.lastSyncResult {
                    HStack {
                        Text("Emails processed:")
                        Spacer()
                        Text("\(result.emailsProcessed)")
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)

                    HStack {
                        Text("Memories created:")
                        Spacer()
                        Text("\(result.memoriesCreated)")
                            .foregroundColor(.green)
                    }
                    .font(.caption)

                    HStack {
                        Text("Disposables discarded:")
                        Spacer()
                        Text("\(result.disposablesDiscarded)")
                            .foregroundColor(.orange)
                    }
                    .font(.caption)

                    if !result.errors.isEmpty {
                        DisclosureGroup("Errors (\(result.errors.count))") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(result.errors, id: \.self) { error in
                                    Text("• \(error)")
                                        .font(.caption)
                                        .foregroundColor(.red)
                                }
                            }
                            .padding(.top, 4)
                        }
                        .foregroundColor(.red)
                    }
                }
            } else {
                Text("No sync performed yet")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
    }

    private var advancedSection: some View {
        DisclosureGroup("Advanced Options") {
            VStack(alignment: .leading, spacing: 12) {
                // Confidence threshold (future enhancement)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Disposability Threshold: \(String(format: "%.2f", viewModel.disposabilityThreshold))")
                        .font(.subheadline)

                    Slider(value: $viewModel.disposabilityThreshold, in: 0.5...0.99, step: 0.05)

                    Text("Only discard emails with confidence above this threshold")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Divider()

                // Dangerous actions
                VStack(alignment: .leading, spacing: 8) {
                    Text("Dangerous Actions")
                        .font(.subheadline)
                        .foregroundColor(.red)

                    Button("Resync All Emails") {
                        viewModel.showResyncConfirmation = true
                    }
                    .buttonStyle(.bordered)

                    Button("Delete All Email Memories") {
                        viewModel.showDeleteConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .foregroundColor(.red)
                }
            }
            .padding(.top, 8)
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
        .alert("Resync All Emails?", isPresented: $viewModel.showResyncConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Resync", role: .destructive) {
                Task {
                    await viewModel.resyncAll()
                }
            }
        } message: {
            Text("This will clear the sync cache and re-process all emails from the last \(viewModel.historyLookback) days.")
        }
        .alert("Delete All Email Memories?", isPresented: $viewModel.showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task {
                    await viewModel.deleteAllEmailMemories()
                }
            }
        } message: {
            Text("This will permanently delete all memories extracted from emails. This action cannot be undone.")
        }
    }
}

// MARK: - Email Settings View Model

/// View model for email settings
@MainActor
public class EmailSettingsViewModel: ObservableObject {

    // MARK: - Published Properties

    @Published public var isConnected: Bool = false
    @Published public var isConnecting: Bool = false
    @Published public var userEmail: String?
    @Published public var connectionError: String?

    @Published public var syncFrequency: Int = 15  // minutes (-1 = on-demand, 0 = never)
    @Published public var historyLookback: Int = 180  // days
    @Published public var disposabilityThreshold: Double = 0.90

    @Published public var isSyncing: Bool = false
    @Published public var syncState: SyncState = .idle
    @Published public var lastSyncTime: Date?
    @Published public var lastSyncResult: SyncResult?

    @Published public var showResyncConfirmation: Bool = false
    @Published public var showDeleteConfirmation: Bool = false

    // MARK: - Dependencies

    private let syncManager: GmailSyncManager
    private let authenticator: GmailAuthenticator
    private let fetcher: GmailFetcher

    // MARK: - Initialization

    public init(syncManager: GmailSyncManager, authenticator: GmailAuthenticator, fetcher: GmailFetcher) {
        self.syncManager = syncManager
        self.authenticator = authenticator
        self.fetcher = fetcher
    }

    // MARK: - Connection Management

    public func checkConnectionStatus() async {
        let connected = await authenticator.isAuthenticated()
        isConnected = connected

        if connected {
            userEmail = try? await authenticator.getUserEmail()
        }
    }

    public func connectGmail() async {
        isConnecting = true
        connectionError = nil

        do {
            _ = try await authenticator.authenticate()
            isConnected = true
            userEmail = try? await authenticator.getUserEmail()
        } catch {
            connectionError = error.localizedDescription
            isConnected = false
        }

        isConnecting = false
    }

    public func disconnectGmail() async {
        do {
            try await authenticator.disconnect()
            isConnected = false
            userEmail = nil

            // Stop scheduled sync
            await syncManager.stopScheduledSync()
        } catch {
            connectionError = error.localizedDescription
        }
    }

    // MARK: - Sync Management

    public func syncNow() async {
        guard !isSyncing else { return }

        isSyncing = true

        do {
            let result = try await syncManager.syncNow()
            lastSyncResult = result
            lastSyncTime = Date()

            // Update state
            syncState = await syncManager.getCurrentState()
        } catch {
            connectionError = error.localizedDescription
        }

        isSyncing = false
    }

    public func updateSyncFrequency(_ minutes: Int) async {
        syncFrequency = minutes

        if minutes > 0 {
            // Start scheduled sync
            await syncManager.startScheduledSync(intervalMinutes: minutes)
        } else {
            // Stop scheduled sync
            await syncManager.stopScheduledSync()
        }
    }

    public func updateHistoryLookback(_ days: Int) async {
        historyLookback = days

        await syncManager.setSyncConfiguration(lookbackDays: days)
    }

    public func resyncAll() async {
        // Clear caches
        await fetcher.clearCache()

        // Reset last sync time
        UserDefaults.standard.removeObject(forKey: "gmailLastSyncTime")
        lastSyncTime = nil

        // Trigger sync
        await syncNow()
    }

    public func deleteAllEmailMemories() async {
        // This would require a MemoryStore method to delete by source
        // For now, this is a placeholder
        connectionError = "Delete all memories not yet implemented"
    }

    // MARK: - Computed Properties

    public var syncStateDescription: String {
        switch syncState {
        case .idle:
            return "Idle"
        case .fetching:
            return "Fetching emails..."
        case .classifying:
            return "Classifying emails..."
        case .extracting:
            return "Extracting memories..."
        case .storing:
            return "Storing memories..."
        case .done:
            return "Done"
        case .error(let message):
            return "Error: \(message)"
        }
    }

    public var lastSyncTimeFormatted: String {
        guard let lastSync = lastSyncTime else { return "Never" }

        let interval = Date().timeIntervalSince(lastSync)

        if interval < 60 {
            return "Just now"
        } else if interval < 3600 {
            let minutes = Int(interval / 60)
            return "\(minutes) min\(minutes == 1 ? "" : "s") ago"
        } else if interval < 86400 {
            let hours = Int(interval / 3600)
            return "\(hours) hour\(hours == 1 ? "" : "s") ago"
        } else {
            let days = Int(interval / 86400)
            return "\(days) day\(days == 1 ? "" : "s") ago"
        }
    }
}

// MARK: - Preview

#if DEBUG
struct EmailSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        let store = try! MemoryStore()
        let authenticator = GmailAuthenticator(clientId: "test", clientSecret: "test")
        let fetcher = GmailFetcher()
        let classifier = EmailClassifier()
        let extractor = EmailMemoryExtractor(store: store)
        let syncManager = GmailSyncManager(
            authenticator: authenticator,
            fetcher: fetcher,
            classifier: classifier,
            extractor: extractor
        )
        let viewModel = EmailSettingsViewModel(
            syncManager: syncManager,
            authenticator: authenticator,
            fetcher: fetcher
        )

        EmailSettingsView(viewModel: viewModel)
    }
}
#endif
