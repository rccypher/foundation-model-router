//
//  MemoryBrowser.swift
//  Foundation Model Router
//
//  SwiftUI settings panel for memory management.
//  Implements FR-240-243.
//

import SwiftUI
import Models

/// Memory browser view model
@MainActor
public class MemoryBrowserViewModel: ObservableObject {

    // MARK: - Published Properties

    @Published public var memories: [Memory] = []
    @Published public var searchText: String = ""
    @Published public var selectedCategory: MemoryCategory?
    @Published public var sortOrder: SortOrder = .dateDescending
    @Published public var isLoading: Bool = false
    @Published public var errorMessage: String?

    // MARK: - Dependencies

    private let store: MemoryStore
    private let vectorIndex: VectorIndexManager

    // MARK: - Initialization

    public init(store: MemoryStore, vectorIndex: VectorIndexManager) {
        self.store = store
        self.vectorIndex = vectorIndex
    }

    // MARK: - Actions

    /// Load all memories
    public func loadMemories() async {
        isLoading = true
        errorMessage = nil

        do {
            var fetchedMemories = try await store.all()

            // Apply filters
            if let category = selectedCategory {
                fetchedMemories = fetchedMemories.filter { $0.category == category }
            }

            // Apply sorting
            fetchedMemories = sort(memories: fetchedMemories, by: sortOrder)

            memories = fetchedMemories
        } catch {
            errorMessage = "Failed to load memories: \(error.localizedDescription)"
        }

        isLoading = false
    }

    /// Search memories
    public func search(_ query: String) async {
        guard !query.isEmpty else {
            await loadMemories()
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            // Use hybrid search
            let results = try await vectorIndex.search(query: query, topK: 100)
            var fetchedMemories = results.map { $0.memory }

            // Apply category filter
            if let category = selectedCategory {
                fetchedMemories = fetchedMemories.filter { $0.category == category }
            }

            // Apply sorting
            fetchedMemories = sort(memories: fetchedMemories, by: sortOrder)

            memories = fetchedMemories
        } catch {
            errorMessage = "Search failed: \(error.localizedDescription)"
        }

        isLoading = false
    }

    /// Delete a memory
    public func delete(_ memory: Memory) async {
        do {
            try await store.delete(id: memory.id)
            memories.removeAll { $0.id == memory.id }
        } catch {
            errorMessage = "Failed to delete memory: \(error.localizedDescription)"
        }
    }

    /// Update a memory
    public func update(_ memory: Memory) async {
        do {
            try await store.update(memory)

            // Update in list
            if let index = memories.firstIndex(where: { $0.id == memory.id }) {
                memories[index] = memory
            }
        } catch {
            errorMessage = "Failed to update memory: \(error.localizedDescription)"
        }
    }

    /// Export memories to JSON
    public func export() async -> URL? {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted

            let data = try encoder.encode(memories)

            // Create temporary file
            let tempDir = FileManager.default.temporaryDirectory
            let filename = "memories-\(Int(Date().timeIntervalSince1970)).json"
            let fileURL = tempDir.appendingPathComponent(filename)

            try data.write(to: fileURL)

            return fileURL
        } catch {
            errorMessage = "Failed to export: \(error.localizedDescription)"
            return nil
        }
    }

    /// Prune old memories
    public func prune(olderThanDays: Int) async {
        do {
            try await store.deleteOlderThan(days: olderThanDays)
            await loadMemories()
        } catch {
            errorMessage = "Failed to prune: \(error.localizedDescription)"
        }
    }

    // MARK: - Helper Methods

    private func sort(memories: [Memory], by order: SortOrder) -> [Memory] {
        switch order {
        case .dateDescending:
            return memories.sorted { $0.createdAt > $1.createdAt }
        case .dateAscending:
            return memories.sorted { $0.createdAt < $1.createdAt }
        case .relevanceDescending:
            return memories.sorted { $0.relevance > $1.relevance }
        case .confidenceDescending:
            return memories.sorted { $0.confidence > $1.confidence }
        case .categoryAZ:
            return memories.sorted { $0.category.rawValue < $1.category.rawValue }
        }
    }
}

/// Sort order options
public enum SortOrder: String, CaseIterable {
    case dateDescending = "Date (Newest)"
    case dateAscending = "Date (Oldest)"
    case relevanceDescending = "Relevance"
    case confidenceDescending = "Confidence"
    case categoryAZ = "Category (A-Z)"
}

// MARK: - SwiftUI Views

/// Main memory browser view
public struct MemoryBrowser: View {
    @StateObject var viewModel: MemoryBrowserViewModel

    public init(viewModel: MemoryBrowserViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Search and filters
            searchBar

            // Memory list
            if viewModel.isLoading {
                ProgressView("Loading memories...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.memories.isEmpty {
                Text("No memories found")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                memoryList
            }

            // Action buttons
            actionButtons
        }
        .task {
            await viewModel.loadMemories()
        }
    }

    private var searchBar: some View {
        VStack(spacing: 8) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)

                TextField("Search memories...", text: $viewModel.searchText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task {
                            await viewModel.search(viewModel.searchText)
                        }
                    }

                if !viewModel.searchText.isEmpty {
                    Button(action: {
                        viewModel.searchText = ""
                        Task {
                            await viewModel.loadMemories()
                        }
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.top, 12)

            // Filters
            HStack {
                // Category filter
                Picker("Category", selection: $viewModel.selectedCategory) {
                    Text("All Categories").tag(nil as MemoryCategory?)
                    ForEach(MemoryCategory.allCases, id: \.self) { category in
                        Text(category.rawValue.capitalized).tag(category as MemoryCategory?)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 200)

                Spacer()

                // Sort order
                Picker("Sort", selection: $viewModel.sortOrder) {
                    ForEach(SortOrder.allCases, id: \.self) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 200)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

            Divider()
        }
        .onChange(of: viewModel.selectedCategory) {
            Task {
                if viewModel.searchText.isEmpty {
                    await viewModel.loadMemories()
                } else {
                    await viewModel.search(viewModel.searchText)
                }
            }
        }
        .onChange(of: viewModel.sortOrder) {
            Task {
                if viewModel.searchText.isEmpty {
                    await viewModel.loadMemories()
                } else {
                    await viewModel.search(viewModel.searchText)
                }
            }
        }
    }

    private var memoryList: some View {
        List {
            ForEach(viewModel.memories, id: \.id) { memory in
                MemoryRow(memory: memory, onDelete: {
                    Task {
                        await viewModel.delete(memory)
                    }
                })
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button("Export") {
                Task {
                    if let fileURL = await viewModel.export() {
                        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                    }
                }
            }

            Button("Prune Old") {
                Task {
                    await viewModel.prune(olderThanDays: 90)
                }
            }

            Spacer()

            if let error = viewModel.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
    }
}

/// Individual memory row
struct MemoryRow: View {
    let memory: Memory
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                // Category badge
                Text(memory.category.rawValue.uppercased())
                    .font(.caption2)
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(categoryColor(memory.category))
                    .cornerRadius(4)

                // Content
                Text(memory.content)
                    .font(.body)
                    .lineLimit(3)

                // Metadata
                HStack(spacing: 12) {
                    Label("\(Int(memory.confidence * 100))%", systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Label("\(Int(memory.relevance * 100))%", systemImage: "star")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text(dateString(from: memory.createdAt))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func categoryColor(_ category: MemoryCategory) -> Color {
        switch category {
        case .fact:
            return .blue
        case .decisionContext:
            return .purple
        case .relationshipNetwork:
            return .green
        case .project:
            return .orange
        case .preference:
            return .pink
        case .constraint:
            return .red
        }
    }

    private func dateString(from timestamp: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - MemoryCategory Extension

extension MemoryCategory: CaseIterable {
    public static var allCases: [MemoryCategory] {
        return [.fact, .decisionContext, .relationshipNetwork, .project, .preference, .constraint]
    }
}
