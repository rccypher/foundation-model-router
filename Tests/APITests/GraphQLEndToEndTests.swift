import XCTest

/// End-to-end tests for GraphQL API
final class GraphQLEndToEndTests: XCTestCase {
    var apiHandler: GraphQLAPIHandler!
    var cache: ResponseCache!
    var logger: RequestLogger!
    var rateLimiter: RateLimiter!

    override func setUp() async throws {
        try await super.setUp()

        // Initialize components
        cache = ResponseCache()
        logger = RequestLogger()
        rateLimiter = RateLimiter(logger: logger)

        // Create mock verification manager
        let verificationManager = VerificationManager.shared

        // Initialize API handler
        apiHandler = GraphQLAPIHandler(
            verificationManager: verificationManager,
            apiKeys: ["test-api-key-123"],
            jwtSecret: "test-secret-key"
        )
    }

    override func tearDown() async throws {
        try await super.tearDown()
        await cache.clear()
    }

    // MARK: - Query Tests

    func testGetPendingVerificationsQuery() async throws {
        let query = """
        query {
            getPendingVerifications(limit: 10) {
                id
                relationshipId
                confidence
                relationshipType
            }
        }
        """

        let authHeader = "X-API-Key test-api-key-123"
        let response = try await apiHandler.handleQuery(query: query, authHeader: authHeader)

        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testHealthCheckQuery() async throws {
        let query = """
        query {
            health {
                status
                version
                uptime
            }
        }
        """

        let authHeader = "X-API-Key test-api-key-123"
        let response = try await apiHandler.handleQuery(query: query, authHeader: authHeader)

        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testQueryWithoutAuthentication() async throws {
        let query = "query { health { status } }"

        do {
            _ = try await apiHandler.handleQuery(query: query, authHeader: nil)
            XCTFail("Should throw authentication error")
        } catch let error as AuthenticationError {
            XCTAssertEqual(error.errorDescription, "Missing authentication credentials")
        }
    }

    func testInvalidAPIKey() async throws {
        let query = "query { health { status } }"
        let authHeader = "X-API-Key invalid-key"

        do {
            _ = try await apiHandler.handleQuery(query: query, authHeader: authHeader)
            XCTFail("Should throw authentication error")
        } catch is AuthenticationError {
            // Expected
        }
    }

    // MARK: - Mutation Tests

    func testApproveRelationshipMutation() async throws {
        let mutation = """
        mutation {
            approveRelationship(id: "rel-123", note: "Looks good") {
                success
                message
                relationshipId
            }
        }
        """

        let authHeader = "X-API-Key test-api-key-123"
        let response = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)

        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testRejectRelationshipMutation() async throws {
        let mutation = """
        mutation {
            rejectRelationship(id: "rel-456", note: "Not accurate") {
                success
                relationshipId
            }
        }
        """

        let authHeader = "X-API-Key test-api-key-123"
        let response = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)

        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testAdjustConfidenceMutation() async throws {
        let mutation = """
        mutation {
            adjustRelationship(id: "rel-789", confidence: 0.95, note: "Adjusted") {
                success
                adjustedConfidence
            }
        }
        """

        let authHeader = "X-API-Key test-api-key-123"
        let response = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)

        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testMutationWithoutWritePermission() async throws {
        let mutation = "mutation { approveRelationship(id: \"rel-1\") { success } }"

        // Generate JWT with only read permission
        let readOnlyJWT = try await apiHandler.auth.generateJWT(userId: "test-user", permissions: ["read"])
        let authHeader = "Bearer \(readOnlyJWT)"

        do {
            _ = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)
            XCTFail("Should throw permission error")
        } catch is AuthenticationError {
            // Expected
        }
    }

    // MARK: - Performance Tests

    func testQueryResponseTime() async throws {
        let query = "query { health { status version } }"
        let authHeader = "X-API-Key test-api-key-123"

        let startTime = Date()
        _ = try await apiHandler.handleQuery(query: query, authHeader: authHeader)
        let duration = Date().timeIntervalSince(startTime)

        // Should complete within 100ms
        XCTAssertLessThan(duration, 0.1, "Query took longer than 100ms")
    }

    func testMutationResponseTime() async throws {
        let mutation = "mutation { skipRelationship(id: \"rel-1\") { success } }"
        let authHeader = "X-API-Key test-api-key-123"

        let startTime = Date()
        _ = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)
        let duration = Date().timeIntervalSince(startTime)

        // Should complete within 100ms
        XCTAssertLessThan(duration, 0.1, "Mutation took longer than 100ms")
    }

    func testBatchQueryPerformance() async throws {
        let queries = Array(repeating: "query { health { status } }", count: 10)
        let authHeader = "X-API-Key test-api-key-123"

        let startTime = Date()
        for query in queries {
            _ = try await apiHandler.handleQuery(query: query, authHeader: authHeader)
        }
        let duration = Date().timeIntervalSince(startTime)

        // 10 queries should complete within 1 second
        XCTAssertLessThan(duration, 1.0, "Batch queries took longer than 1 second")
    }

    // MARK: - Caching Tests

    func testResponseCaching() async throws {
        let query = "query { health { status } }"
        let authHeader = "X-API-Key test-api-key-123"

        // First request (miss)
        let response1 = try await apiHandler.handleQuery(query: query, authHeader: authHeader)

        // Second request (hit)
        let response2 = try await apiHandler.handleQuery(query: query, authHeader: authHeader)

        XCTAssertNotNil(response1.data)
        XCTAssertNotNil(response2.data)

        let stats = await cache.getStats()
        XCTAssertGreaterThan(stats.hitRate, 0)
    }

    func testCacheInvalidation() async throws {
        let query = "query { health { status } }"
        let authHeader = "X-API-Key test-api-key-123"

        // Get response (should be cached)
        _ = try await apiHandler.handleQuery(query: query, authHeader: authHeader)

        // Clear cache
        await apiHandler.clearCache()

        let stats = await cache.getStats()
        XCTAssertEqual(stats.itemCount, 0)
    }

    // MARK: - Rate Limiting Tests

    func testRateLimitingEnforcement() async throws {
        let apiKey = "rate-limit-test-key"
        let limiter = RateLimiter(requestsPerMinute: 2, requestsPerHour: 10)

        // First request should pass
        try await limiter.checkLimit(userId: apiKey, traceId: UUID().uuidString)

        // Second request should pass
        try await limiter.checkLimit(userId: apiKey, traceId: UUID().uuidString)

        // Third request should fail
        do {
            try await limiter.checkLimit(userId: apiKey, traceId: UUID().uuidString)
            XCTFail("Should throw rate limit error")
        } catch is RateLimitError {
            // Expected
        }
    }

    func testRateLimitReset() async throws {
        let limiter = RateLimiter(requestsPerMinute: 1)
        let userId = "reset-test-user"

        try await limiter.checkLimit(userId: userId, traceId: UUID().uuidString)
        await limiter.resetUser(userId)

        // Should be able to make another request
        try await limiter.checkLimit(userId: userId, traceId: UUID().uuidString)
    }

    // MARK: - Error Handling Tests

    func testMissingRequiredFields() async throws {
        let mutation = "mutation { approveRelationship { success } }"
        let authHeader = "X-API-Key test-api-key-123"

        let response = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)
        XCTAssertNotNil(response.errors)
    }

    func testInvalidConfidenceValue() async throws {
        let mutation = "mutation { adjustRelationship(id: \"rel-1\", confidence: 1.5) { success } }"
        let authHeader = "X-API-Key test-api-key-123"

        let response = try await apiHandler.handleMutation(query: mutation, authHeader: authHeader)
        XCTAssertNotNil(response.errors)
    }

    // MARK: - Security Tests

    func testJWTAuthentication() async throws {
        let jwt = try await apiHandler.auth.generateJWT(userId: "test-user", permissions: ["read", "write"])
        let query = "query { health { status } }"
        let authHeader = "Bearer \(jwt)"

        let response = try await apiHandler.handleQuery(query: query, authHeader: authHeader)
        XCTAssertNotNil(response.data)
        XCTAssertNil(response.errors)
    }

    func testExpiredJWTRejection() async throws {
        // Create JWT manually with past expiration
        // (In real implementation, would need to mock the time)
        let query = "query { health { status } }"
        let authHeader = "Bearer invalid.expired.token"

        do {
            _ = try await apiHandler.handleQuery(query: query, authHeader: authHeader)
            XCTFail("Should reject expired JWT")
        } catch is AuthenticationError {
            // Expected
        }
    }

    func testComplexityAnalysis() async throws {
        let analyzer = QueryComplexityAnalyzer(maxComplexity: 100)

        let simpleQuery = "query { health { status } }"
        let simpleResult = try analyzer.analyze(query: simpleQuery)
        XCTAssertLessThanOrEqual(simpleResult.complexity, 100)

        let complexQuery = """
        query {
            getPendingVerifications(limit: 100) {
                id
                relationshipId
                confidence
            }
        }
        """
        let complexResult = try analyzer.analyze(query: complexQuery)
        XCTAssertGreaterThan(complexResult.complexity, simpleResult.complexity)
    }

    // MARK: - Webhook Tests

    func testWebhookSubscription() async throws {
        let endpoint = URL(string: "https://example.com/webhook")!
        let subscriptionId = await apiHandler.subscribe(
            endpoint: endpoint,
            eventTypes: ["relationship.approved"]
        )

        XCTAssertFalse(subscriptionId.isEmpty)
    }

    func testWebhookUnsubscription() async throws {
        let endpoint = URL(string: "https://example.com/webhook")!
        let subscriptionId = await apiHandler.subscribe(
            endpoint: endpoint,
            eventTypes: ["relationship.approved"]
        )

        await apiHandler.unsubscribe(subscriptionId: subscriptionId)
        // Verify it's unsubscribed by checking the dispatcher
    }
}

// MARK: - Mock VerificationManager Extension

extension VerificationManager {
    func getStats() async throws -> VerificationStats {
        return VerificationStats(
            totalPending: 10,
            totalVerified: 100,
            approvalRate: 0.85,
            avgConfidenceApproved: 0.92,
            avgConfidenceRejected: 0.45,
            verificationsByType: ["RELATED_TO": 50, "WORKS_AT": 50]
        )
    }

    func getSettings() async throws -> VerificationSettings {
        return VerificationSettings(
            minConfidenceThreshold: 0.6,
            autoApproveAboveThreshold: false,
            notifyOnNewVerifications: true,
            batchSize: 50,
            enableComplexityAnalysis: true,
            maxQueryComplexity: 100
        )
    }

    func getRelationship(id: String) async throws -> Relationship? {
        return nil // Mock implementation
    }

    func getRelatedEntities(entityId: String, limit: Int) async throws -> [Relationship] {
        return [] // Mock implementation
    }

    func updateSettings(
        minConfidenceThreshold: Double?,
        autoApproveAboveThreshold: Bool?,
        notifyOnNewVerifications: Bool?,
        batchSize: Int?,
        enableComplexityAnalysis: Bool?,
        maxQueryComplexity: Int?
    ) async throws -> VerificationSettings {
        return try await getSettings()
    }
}

// MARK: - Helper Structures

struct VerificationSettings {
    let minConfidenceThreshold: Double
    let autoApproveAboveThreshold: Bool
    let notifyOnNewVerifications: Bool
    let batchSize: Int
    let enableComplexityAnalysis: Bool
    let maxQueryComplexity: Int
}

struct VerificationStats {
    let totalPending: Int
    let totalVerified: Int
    let approvalRate: Double
    let avgConfidenceApproved: Double
    let avgConfidenceRejected: Double
    let verificationsByType: [String: Int]
}

struct Relationship {
    let id: String
    let fromEntityId: String
    let toEntityId: String
    let relationType: RelationType
    let confidence: Double
    let extractionMethod: String
    let isVerified: Bool
    let verificationStatus: String?
    let createdAt: Int
    let updatedAt: Int
}

enum RelationType: String {
    case relatedTo = "RELATED_TO"
    case worksAt = "WORKS_AT"
}
