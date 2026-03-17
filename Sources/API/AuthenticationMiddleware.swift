import Foundation
import CommonCrypto

/// Authentication middleware for GraphQL API with API key and JWT support
public struct AuthenticationMiddleware {
    private let validApiKeys: Set<String>
    private let jwtSecret: String
    private let jwtExpiration: TimeInterval
    private let logger: RequestLogger
    private let rateLimiter: RateLimiter

    public init(
        validApiKeys: [String],
        jwtSecret: String,
        jwtExpiration: TimeInterval = 3600,
        logger: RequestLogger,
        rateLimiter: RateLimiter
    ) {
        self.validApiKeys = Set(validApiKeys)
        self.jwtSecret = jwtSecret
        self.jwtExpiration = jwtExpiration
        self.logger = logger
        self.rateLimiter = rateLimiter
    }

    // MARK: - Authentication Methods

    /// Authenticate using API key from header
    public func authenticateWithAPIKey(
        apiKey: String,
        traceId: String
    ) async throws -> AuthContext {
        guard validApiKeys.contains(apiKey) else {
            await logger.logAuthentication(traceId: traceId, method: "api_key", success: false)
            throw AuthenticationError.invalidAPIKey
        }

        // Check rate limit
        try await rateLimiter.checkLimit(userId: apiKey, traceId: traceId)

        await logger.logAuthentication(traceId: traceId, method: "api_key", success: true)

        return AuthContext(
            userId: apiKey,
            authMethod: .apiKey,
            expiresAt: Date().addingTimeInterval(86400),
            permissions: ["read", "write"],
            traceId: traceId
        )
    }

    /// Authenticate using JWT token
    public func authenticateWithJWT(
        token: String,
        traceId: String
    ) async throws -> AuthContext {
        do {
            let claims = try verifyJWT(token)

            // Check rate limit
            try await rateLimiter.checkLimit(userId: claims.sub, traceId: traceId)

            await logger.logAuthentication(traceId: traceId, method: "jwt", success: true)

            return AuthContext(
                userId: claims.sub,
                authMethod: .jwt,
                expiresAt: Date(timeIntervalSince1970: claims.exp),
                permissions: claims.permissions,
                traceId: traceId
            )
        } catch {
            await logger.logAuthentication(traceId: traceId, method: "jwt", success: false)
            throw AuthenticationError.invalidJWT(error.localizedDescription)
        }
    }

    /// Generate JWT token
    public func generateJWT(userId: String, permissions: [String] = ["read"]) throws -> String {
        let now = Date()
        let expiresAt = now.addingTimeInterval(jwtExpiration)

        let header = JWTHeader(alg: "HS256", typ: "JWT")
        let payload = JWTPayload(
            sub: userId,
            iat: Int(now.timeIntervalSince1970),
            exp: Int(expiresAt.timeIntervalSince1970),
            permissions: permissions
        )

        let encodedHeader = try encodeJWTPart(header)
        let encodedPayload = try encodeJWTPart(payload)

        let message = "\(encodedHeader).\(encodedPayload)"
        let signature = try createJWTSignature(message: message, secret: jwtSecret)

        return "\(message).\(signature)"
    }

    // MARK: - Authorization

    /// Check if user has required permission
    public func hasPermission(_ context: AuthContext, permission: String) -> Bool {
        context.permissions.contains(permission)
    }

    /// Check if token is expired
    public func isExpired(_ context: AuthContext) -> Bool {
        context.expiresAt < Date()
    }

    // MARK: - Private Helpers

    private func verifyJWT(_ token: String) throws -> JWTPayload {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else {
            throw AuthenticationError.invalidJWT("Invalid JWT format")
        }

        let headerData = try Data(base64Encoded: String(parts[0]), options: .ignoreUnknownCharacters)
        let payloadData = try Data(base64Encoded: String(parts[1]), options: .ignoreUnknownCharacters)

        let decoder = JSONDecoder()
        let payload = try decoder.decode(JWTPayload.self, from: payloadData)

        // Verify signature
        let message = "\(parts[0]).\(parts[1])"
        let expectedSignature = try createJWTSignature(message: message, secret: jwtSecret)

        guard String(parts[2]) == expectedSignature else {
            throw AuthenticationError.invalidJWT("Invalid signature")
        }

        // Check expiration
        guard payload.exp > Int(Date().timeIntervalSince1970) else {
            throw AuthenticationError.invalidJWT("Token expired")
        }

        return payload
    }

    private func createJWTSignature(message: String, secret: String) throws -> String {
        guard let messageData = message.data(using: .utf8),
              let secretData = secret.data(using: .utf8) else {
            throw AuthenticationError.invalidJWT("Invalid encoding")
        }

        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        messageData.withUnsafeBytes { messageBuffer in
            secretData.withUnsafeBytes { secretBuffer in
                CCHmac(
                    CCHmacAlgorithm(kCCHmacAlgSHA256),
                    secretBuffer.baseAddress,
                    secretData.count,
                    messageBuffer.baseAddress,
                    messageData.count,
                    &digest
                )
            }
        }

        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func encodeJWTPart<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        let data = try encoder.encode(value)
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Types

public struct AuthContext {
    public let userId: String
    public let authMethod: AuthMethod
    public let expiresAt: Date
    public let permissions: [String]
    public let traceId: String

    public enum AuthMethod {
        case apiKey
        case jwt
    }
}

struct JWTHeader: Codable {
    let alg: String
    let typ: String
}

struct JWTPayload: Codable {
    let sub: String
    let iat: Int
    let exp: Int
    let permissions: [String]
}

// MARK: - Errors

public enum AuthenticationError: Error, LocalizedError {
    case invalidAPIKey
    case invalidJWT(String)
    case missingCredentials
    case expiredToken

    public var errorDescription: String? {
        switch self {
        case .invalidAPIKey:
            return "Invalid API key"
        case .invalidJWT(let reason):
            return "Invalid JWT token: \(reason)"
        case .missingCredentials:
            return "Missing authentication credentials"
        case .expiredToken:
            return "Token has expired"
        }
    }
}
