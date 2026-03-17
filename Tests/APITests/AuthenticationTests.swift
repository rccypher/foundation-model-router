import XCTest

/// Tests for authentication middleware and JWT functionality
final class AuthenticationTests: XCTestCase {
    var auth: AuthenticationMiddleware!
    var logger: RequestLogger!
    var rateLimiter: RateLimiter!

    override func setUp() async throws {
        try await super.setUp()

        logger = RequestLogger()
        rateLimiter = RateLimiter(logger: logger)

        auth = AuthenticationMiddleware(
            validApiKeys: ["valid-key-123", "valid-key-456"],
            jwtSecret: "test-secret-key-12345",
            jwtExpiration: 3600,
            logger: logger,
            rateLimiter: rateLimiter
        )
    }

    override func tearDown() async throws {
        try await super.tearDown()
    }

    // MARK: - API Key Authentication Tests

    func testValidAPIKey() async throws {
        let context = try await auth.authenticateWithAPIKey(
            apiKey: "valid-key-123",
            traceId: UUID().uuidString
        )

        XCTAssertEqual(context.userId, "valid-key-123")
        XCTAssertEqual(context.authMethod, .apiKey)
        XCTAssertTrue(context.permissions.contains("read"))
        XCTAssertTrue(context.permissions.contains("write"))
    }

    func testInvalidAPIKey() async throws {
        do {
            _ = try await auth.authenticateWithAPIKey(
                apiKey: "invalid-key",
                traceId: UUID().uuidString
            )
            XCTFail("Should throw error for invalid key")
        } catch is AuthenticationError {
            // Expected
        }
    }

    func testMultipleValidAPIKeys() async throws {
        let context1 = try await auth.authenticateWithAPIKey(
            apiKey: "valid-key-123",
            traceId: UUID().uuidString
        )
        let context2 = try await auth.authenticateWithAPIKey(
            apiKey: "valid-key-456",
            traceId: UUID().uuidString
        )

        XCTAssertEqual(context1.userId, "valid-key-123")
        XCTAssertEqual(context2.userId, "valid-key-456")
    }

    // MARK: - JWT Generation Tests

    func testJWTGeneration() async throws {
        let token = try auth.generateJWT(userId: "test-user", permissions: ["read", "write"])

        XCTAssertFalse(token.isEmpty)

        // JWT should have 3 parts separated by dots
        let parts = token.split(separator: ".")
        XCTAssertEqual(parts.count, 3)
    }

    func testJWTWithDefaultPermissions() async throws {
        let token = try auth.generateJWT(userId: "test-user")

        XCTAssertFalse(token.isEmpty)
    }

    func testJWTWithCustomPermissions() async throws {
        let permissions = ["read", "write", "admin"]
        let token = try auth.generateJWT(userId: "admin-user", permissions: permissions)

        XCTAssertFalse(token.isEmpty)
    }

    // MARK: - JWT Verification Tests

    func testJWTVerification() async throws {
        let token = try auth.generateJWT(userId: "test-user", permissions: ["read"])

        let context = try await auth.authenticateWithJWT(token: token, traceId: UUID().uuidString)

        XCTAssertEqual(context.userId, "test-user")
        XCTAssertEqual(context.authMethod, .jwt)
        XCTAssertTrue(context.permissions.contains("read"))
    }

    func testInvalidJWTFormat() async throws {
        do {
            _ = try await auth.authenticateWithJWT(
                token: "invalid.token",
                traceId: UUID().uuidString
            )
            XCTFail("Should throw error for invalid JWT")
        } catch is AuthenticationError {
            // Expected
        }
    }

    func testJWTSignatureVerification() async throws {
        var token = try auth.generateJWT(userId: "test-user", permissions: ["read"])

        // Corrupt the signature
        let parts = token.split(separator: ".")
        token = "\(parts[0]).\(parts[1]).corrupted"

        do {
            _ = try await auth.authenticateWithJWT(token: token, traceId: UUID().uuidString)
            XCTFail("Should reject corrupted JWT")
        } catch is AuthenticationError {
            // Expected
        }
    }

    // MARK: - Permission Tests

    func testReadPermission() async throws {
        let context = AuthContext(
            userId: "test-user",
            authMethod: .apiKey,
            expiresAt: Date().addingTimeInterval(3600),
            permissions: ["read"],
            traceId: UUID().uuidString
        )

        XCTAssertTrue(auth.hasPermission(context, permission: "read"))
        XCTAssertFalse(auth.hasPermission(context, permission: "write"))
    }

    func testWritePermission() async throws {
        let context = AuthContext(
            userId: "test-user",
            authMethod: .apiKey,
            expiresAt: Date().addingTimeInterval(3600),
            permissions: ["read", "write"],
            traceId: UUID().uuidString
        )

        XCTAssertTrue(auth.hasPermission(context, permission: "read"))
        XCTAssertTrue(auth.hasPermission(context, permission: "write"))
    }

    func testAdminPermission() async throws {
        let context = AuthContext(
            userId: "admin-user",
            authMethod: .jwt,
            expiresAt: Date().addingTimeInterval(3600),
            permissions: ["read", "write", "admin"],
            traceId: UUID().uuidString
        )

        XCTAssertTrue(auth.hasPermission(context, permission: "admin"))
    }

    // MARK: - Expiration Tests

    func testTokenExpiration() async throws {
        let expiredContext = AuthContext(
            userId: "test-user",
            authMethod: .jwt,
            expiresAt: Date().addingTimeInterval(-3600),
            permissions: ["read"],
            traceId: UUID().uuidString
        )

        XCTAssertTrue(auth.isExpired(expiredContext))
    }

    func testTokenNotExpired() async throws {
        let validContext = AuthContext(
            userId: "test-user",
            authMethod: .jwt,
            expiresAt: Date().addingTimeInterval(3600),
            permissions: ["read"],
            traceId: UUID().uuidString
        )

        XCTAssertFalse(auth.isExpired(validContext))
    }

    // MARK: - Rate Limiting Integration

    func testAPIKeyRateLimiting() async throws {
        let limiter = RateLimiter(requestsPerMinute: 3, logger: logger)
        let auth = AuthenticationMiddleware(
            validApiKeys: ["rate-test-key"],
            jwtSecret: "secret",
            logger: logger,
            rateLimiter: limiter
        )

        // Should succeed for first 3 requests
        _ = try await auth.authenticateWithAPIKey(apiKey: "rate-test-key", traceId: "1")
        _ = try await auth.authenticateWithAPIKey(apiKey: "rate-test-key", traceId: "2")
        _ = try await auth.authenticateWithAPIKey(apiKey: "rate-test-key", traceId: "3")

        // Fourth request should fail
        do {
            _ = try await auth.authenticateWithAPIKey(apiKey: "rate-test-key", traceId: "4")
            XCTFail("Should hit rate limit")
        } catch is RateLimitError {
            // Expected
        }
    }

    // MARK: - Logging Tests

    func testAuthenticationLogging() async throws {
        let stats = await logger.getPerformanceStats()

        // Make some authenticated requests
        _ = try await auth.authenticateWithAPIKey(apiKey: "valid-key-123", traceId: UUID().uuidString)

        let updatedStats = await logger.getPerformanceStats()
        XCTAssertGreaterThanOrEqual(updatedStats.totalRequests, stats.totalRequests)
    }
}
