//
//  DocumentIndexerTests.swift
//  Foundation Model Router Tests
//
//  Unit tests for document indexing with entity extraction.
//

import XCTest
@testable import Models

class DocumentIndexerTests: XCTestCase {

    var indexer: DocumentIndexer!
    var memoryStore: MemoryStore!
    var entityResolver: EntityResolver!

    override func setUp() async throws {
        try await super.setUp()
        memoryStore = try MemoryStore()
        entityResolver = EntityResolver()
        entityResolver.initialize(memoryStore: memoryStore, vectorManager: nil)
        indexer = DocumentIndexer()
        indexer.initialize(memoryStore: memoryStore, entityResolver: entityResolver)
    }

    override func tearDown() async throws {
        try await indexer.reset()
        try await entityResolver.reset()
        try await super.tearDown()
    }

    // MARK: - Basic Indexing Tests

    func testIndexMarkdownDocument() async throws {
        // Create a test markdown file
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("test.md").path

        let content = """
        # Project Overview

        This is about **ProjectX** and **Alice**.

        ## Budget Section

        Alice manages the budget for ProjectX.
        """

        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        // Index the document
        let index = try await indexer.indexDocument(filePath: docPath)

        XCTAssertEqual(index.fileName, "test.md")
        XCTAssertEqual(index.fileType, "md")
        XCTAssertGreaterThan(index.wordCount, 0)
        XCTAssertGreaterThan(index.entities.count, 0)

        // Cleanup
        try FileManager.default.removeItem(atPath: docPath)
    }

    func testDocumentMetadata() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("test.md").path
        let content = "# Test\n\nContent about ProjectX."

        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(filePath: docPath)

        XCTAssertNotNil(index.id)
        XCTAssertEqual(index.filePath, docPath)
        XCTAssertGreaterThan(index.createdAt, 0)
        XCTAssertTrue(index.isHotTier)

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Entity Extraction Tests

    func testEntityExtractionFromContent() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("entities.md").path

        let content = """
        # Alice and Bob's Project

        Alice Johnson manages ProjectX with Bob Smith.
        They work with the Product Team.
        """

        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(filePath: docPath)

        // Should extract entities: Alice, Bob, ProjectX, Product Team
        XCTAssertGreaterThan(index.entities.count, 0)

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Section Parsing Tests

    func testSectionParsing() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("sections.md").path

        let content = """
        # Overview
        This is the overview section about ProjectX.

        # Details
        This is the details section with more information.

        # Conclusion
        Final thoughts about the project.
        """

        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(filePath: docPath)

        XCTAssertGreaterThan(index.sections.count, 0)
        // Should have sections for Overview, Details, Conclusion
        let headings = index.sections.map { $0.heading }
        XCTAssertTrue(headings.contains { $0.contains("Overview") })

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Document Retrieval Tests

    func testGetDocument() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("test.md").path

        try "# Test\n\nContent".write(toFile: docPath, atomically: true, encoding: .utf8)

        let indexed = try await indexer.indexDocument(filePath: docPath)
        let retrieved = indexer.getDocument(filePath: docPath)

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.id, indexed.id)

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Platform Tests

    func testLocalFilePlatform() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("local.md").path

        try "# Local File".write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(
            filePath: docPath,
            platform: .local_file
        )

        XCTAssertEqual(index.platform, "local_file")

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Tier Assignment Tests

    func testHotTierForRecentDocuments() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("recent.md").path

        try "# Recent".write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(filePath: docPath)

        // Recent files should be hot tier
        XCTAssertEqual(index.tier, "hot")

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Deletion Tests

    func testDeleteDocument() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("delete.md").path

        try "# Delete Me".write(toFile: docPath, atomically: true, encoding: .utf8)

        let indexed = try await indexer.indexDocument(filePath: docPath)

        try await indexer.deleteDocument(filePath: docPath)

        let deleted = indexer.getDocument(filePath: docPath)
        XCTAssertNil(deleted)

        try FileManager.default.removeItem(atPath: docPath)
    }

    // MARK: - Word Count Tests

    func testWordCounting() async throws {
        let tempDir = FileManager.default.temporaryDirectory
        let docPath = tempDir.appendingPathComponent("words.md").path

        let content = "This is a test document with ten words in total."
        try content.write(toFile: docPath, atomically: true, encoding: .utf8)

        let index = try await indexer.indexDocument(filePath: docPath)

        XCTAssertEqual(index.wordCount, 10)

        try FileManager.default.removeItem(atPath: docPath)
    }
}
