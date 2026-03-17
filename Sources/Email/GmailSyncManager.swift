//
//  GmailSyncManager.swift
//  Foundation Model Router
//
//  Orchestrate email sync: fetch → classify → extract → store.
//  Implements FR-350, FR-342-343.
//

import Foundation
import Memory

// MARK: - Sync Result

/// Result of a sync operation
public struct SyncResult: Sendable {
    public let emailsProcessed: Int
    public let memoriesCreated: Int
    public let disposablesDiscarded: Int
    public let errors: [String]
    public let syncedAt: Date

    public init(
        emailsProcessed: Int,
        memoriesCreated: Int,
        disposablesDiscarded: Int,
        errors: [String],
        syncedAt: Date = Date()
    ) {
        self.emailsProcessed = emailsProcessed
        self.memoriesCreated = memoriesCreated
        self.disposablesDiscarded = disposablesDiscarded
        self.errors = errors
        self.syncedAt = syncedAt
    }
}

// MARK: - Sync State

/// Current state of sync operation
public enum SyncState: Sendable, Equatable {
    case idle
    case fetching
    case classifying
    case extracting
    case storing
    case done
    case error(String)
}

// MARK: - Gmail Sync Manager

/// Orchestrates email synchronization
public actor GmailSyncManager {

    // MARK: - Properties

    private let authenticator: GmailAuthenticator
    private let fetcher: GmailFetcher
    private let classifier: EmailClassifier
    private let extractor: EmailMemoryExtractor

    private var currentState: SyncState = .idle
    private var lastSyncResult: SyncResult?
    private var syncTimer: Timer?
    private var isSyncing = false

    // Sync configuration
    private var syncIntervalMinutes: Int = 15
    private var lookbackDays: Int = 180
    private var maxDurationSeconds: TimeInterval = 300  // 5 minutes
    private var syncWindowStart: Int = 9   // 9 AM
    private var syncWindowEnd: Int = 21    // 9 PM

    // UserDefaults keys
    private let lastSyncTimeKey = "gmailLastSyncTime"

    // MARK: - Initialization

    public init(
        authenticator: GmailAuthenticator,
        fetcher: GmailFetcher,
        classifier: EmailClassifier,
        extractor: EmailMemoryExtractor
    ) {
        self.authenticator = authenticator
        self.fetcher = fetcher
        self.classifier = classifier
        self.extractor = extractor
    }

    // MARK: - Sync Control

    /// Start scheduled sync
    /// - Parameter intervalMinutes: Interval between syncs (default: 15)
    public func startScheduledSync(intervalMinutes: Int = 15) {
        self.syncIntervalMinutes = intervalMinutes

        // Schedule sync on main actor for Timer
        Task { @MainActor in
            let timer = Timer.scheduledTimer(withTimeInterval: Double(intervalMinutes * 60), repeats: true) { _ in
                Task {
                    await self.performScheduledSync()
                }
            }

            // Store timer reference
            Task {
                await self.storeSyncTimer(timer)
            }

            // Run first sync immediately if within sync window
            await self.performScheduledSync()
        }
    }

    /// Stop scheduled sync
    public func stopScheduledSync() {
        syncTimer?.invalidate()
        syncTimer = nil
    }

    /// Perform sync now (manual trigger)
    /// - Returns: SyncResult with details of sync operation
    public func syncNow() async throws -> SyncResult {
        guard !isSyncing else {
            throw SyncError.syncInProgress
        }

        return try await performSync()
    }

    /// Get current sync state
    public func getCurrentState() -> SyncState {
        return currentState
    }

    /// Get last sync result
    public func getLastSyncResult() -> SyncResult? {
        return lastSyncResult
    }

    /// Get last sync time
    public func getLastSyncTime() -> Date? {
        let timestamp = UserDefaults.standard.double(forKey: lastSyncTimeKey)
        guard timestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

    /// Set sync configuration
    public func setSyncConfiguration(
        intervalMinutes: Int? = nil,
        lookbackDays: Int? = nil,
        syncWindowStart: Int? = nil,
        syncWindowEnd: Int? = nil
    ) {
        if let interval = intervalMinutes {
            self.syncIntervalMinutes = interval
        }
        if let lookback = lookbackDays {
            self.lookbackDays = max(7, min(365, lookback))
        }
        if let start = syncWindowStart {
            self.syncWindowStart = max(0, min(23, start))
        }
        if let end = syncWindowEnd {
            self.syncWindowEnd = max(0, min(23, end))
        }
    }

    // MARK: - Private Sync Logic

    /// Perform scheduled sync (checks sync window)
    private func performScheduledSync() async {
        // Check if within sync window
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: Date())

        guard hour >= syncWindowStart && hour < syncWindowEnd else {
            return  // Outside sync window
        }

        // Perform sync
        do {
            _ = try await performSync()
        } catch {
            print("Scheduled sync failed: \(error.localizedDescription)")
        }
    }

    /// Perform complete sync operation
    private func performSync() async throws -> SyncResult {
        guard !isSyncing else {
            throw SyncError.syncInProgress
        }

        isSyncing = true
        defer { isSyncing = false }

        var errors: [String] = []
        var emailsProcessed = 0
        var memoriesCreated = 0
        var disposablesDiscarded = 0

        // Start timeout timer
        let startTime = Date()

        do {
            // State: Fetching
            currentState = .fetching

            // Get valid access token
            let accessToken = try await authenticator.getValidAccessToken()

            // Calculate from date
            let fromDate = getLastSyncTime() ?? Date().addingTimeInterval(-Double(lookbackDays * 24 * 60 * 60))

            // Fetch emails
            let emails = try await fetcher.fetchEmails(
                from: fromDate,
                accessToken: accessToken,
                lookbackDays: lookbackDays
            )

            // State: Classifying
            currentState = .classifying

            var emailsWithClassifications: [(Email, DisposabilityClass)] = []

            for email in emails {
                // Check timeout
                if Date().timeIntervalSince(startTime) > maxDurationSeconds {
                    errors.append("Sync timeout after \(maxDurationSeconds) seconds")
                    break
                }

                do {
                    let disposability = try await classifier.classifyDisposability(email)
                    emailsWithClassifications.append((email, disposability))

                    // Count disposables
                    if disposability.isDisposable && disposability.confidence > 0.90 {
                        disposablesDiscarded += 1
                    }

                } catch {
                    errors.append("Classification failed for email \(email.messageId): \(error.localizedDescription)")
                }
            }

            emailsProcessed = emails.count

            // State: Extracting
            currentState = .extracting

            for (email, disposability) in emailsWithClassifications {
                // Check timeout
                if Date().timeIntervalSince(startTime) > maxDurationSeconds {
                    errors.append("Sync timeout during extraction")
                    break
                }

                do {
                    let memories = try await extractor.extract(email: email, disposabilityClass: disposability)
                    memoriesCreated += memories.count
                } catch {
                    errors.append("Extraction failed for email \(email.messageId): \(error.localizedDescription)")
                }
            }

            // State: Storing (already done in extractor)
            currentState = .storing

            // Update last sync time
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastSyncTimeKey)

            // State: Done
            currentState = .done

            let result = SyncResult(
                emailsProcessed: emailsProcessed,
                memoriesCreated: memoriesCreated,
                disposablesDiscarded: disposablesDiscarded,
                errors: errors
            )

            lastSyncResult = result
            return result

        } catch {
            currentState = .error(error.localizedDescription)
            errors.append("Sync failed: \(error.localizedDescription)")

            let result = SyncResult(
                emailsProcessed: emailsProcessed,
                memoriesCreated: memoriesCreated,
                disposablesDiscarded: disposablesDiscarded,
                errors: errors
            )

            lastSyncResult = result
            throw error
        }
    }

    /// Set sync timer (on MainActor)
    @MainActor
    private func setSyncTimer(_ timer: Timer) {
        Task {
            await self.storeSyncTimer(timer)
        }
    }

    /// Store sync timer reference
    private func storeSyncTimer(_ timer: Timer) {
        self.syncTimer = timer
    }

    // MARK: - Statistics

    /// Get sync statistics
    public func getSyncStatistics() -> SyncStatistics {
        let lastSync = getLastSyncTime()
        let lastResult = getLastSyncResult()

        return SyncStatistics(
            lastSyncTime: lastSync,
            totalEmailsProcessed: lastResult?.emailsProcessed ?? 0,
            totalMemoriesCreated: lastResult?.memoriesCreated ?? 0,
            totalDisposablesDiscarded: lastResult?.disposablesDiscarded ?? 0,
            lastSyncErrors: lastResult?.errors ?? [],
            isScheduledSyncActive: syncTimer != nil,
            syncIntervalMinutes: syncIntervalMinutes
        )
    }
}

// MARK: - Sync Statistics

/// Sync statistics for display
public struct SyncStatistics: Sendable {
    public let lastSyncTime: Date?
    public let totalEmailsProcessed: Int
    public let totalMemoriesCreated: Int
    public let totalDisposablesDiscarded: Int
    public let lastSyncErrors: [String]
    public let isScheduledSyncActive: Bool
    public let syncIntervalMinutes: Int

    public init(
        lastSyncTime: Date?,
        totalEmailsProcessed: Int,
        totalMemoriesCreated: Int,
        totalDisposablesDiscarded: Int,
        lastSyncErrors: [String],
        isScheduledSyncActive: Bool,
        syncIntervalMinutes: Int
    ) {
        self.lastSyncTime = lastSyncTime
        self.totalEmailsProcessed = totalEmailsProcessed
        self.totalMemoriesCreated = totalMemoriesCreated
        self.totalDisposablesDiscarded = totalDisposablesDiscarded
        self.lastSyncErrors = lastSyncErrors
        self.isScheduledSyncActive = isScheduledSyncActive
        self.syncIntervalMinutes = syncIntervalMinutes
    }

    /// Human-readable last sync time
    public var lastSyncTimeFormatted: String {
        guard let lastSync = lastSyncTime else { return "Never" }

        let interval = Date().timeIntervalSince(lastSync)

        if interval < 60 {
            return "Just now"
        } else if interval < 3600 {
            let minutes = Int(interval / 60)
            return "\(minutes) minute\(minutes == 1 ? "" : "s") ago"
        } else if interval < 86400 {
            let hours = Int(interval / 3600)
            return "\(hours) hour\(hours == 1 ? "" : "s") ago"
        } else {
            let days = Int(interval / 86400)
            return "\(days) day\(days == 1 ? "" : "s") ago"
        }
    }
}

// MARK: - Sync Errors

public enum SyncError: Error, LocalizedError {
    case syncInProgress
    case notAuthenticated
    case timeout
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .syncInProgress:
            return "Sync operation already in progress"
        case .notAuthenticated:
            return "Not authenticated with Gmail"
        case .timeout:
            return "Sync operation timed out"
        case .cancelled:
            return "Sync operation was cancelled"
        }
    }
}
