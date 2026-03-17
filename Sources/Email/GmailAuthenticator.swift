//
//  GmailAuthenticator.swift
//  Foundation Model Router
//
//  OAuth2 authentication flow for Gmail API.
//  Implements FR-310-303.
//

import Foundation
import AppKit
import Models

// MARK: - Gmail Credentials

/// OAuth2 credentials for Gmail API access
public struct GmailCredentials: Codable, Sendable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresAt: Date

    public init(accessToken: String, refreshToken: String, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }

    /// Check if the access token is expired or will expire soon (within 5 minutes)
    public var isExpired: Bool {
        return Date().addingTimeInterval(300) >= expiresAt
    }
}

// MARK: - Gmail Authenticator

/// Manages Gmail OAuth2 authentication and token lifecycle
public actor GmailAuthenticator {

    // MARK: - Constants

    private let keychainService = "FoundationModelRouter.Gmail"
    private let accessTokenKey = "FoundationModelRouter.GmailAccessToken"
    private let refreshTokenKey = "FoundationModelRouter.GmailRefreshToken"
    private let expiresAtKey = "FoundationModelRouter.GmailExpiresAt"
    private let userEmailKey = "FoundationModelRouter.GmailUserEmail"

    // OAuth2 endpoints
    private let authURL = "https://accounts.google.com/o/oauth2/v2/auth"
    private let tokenURL = "https://oauth2.googleapis.com/token"
    private let revokeURL = "https://oauth2.googleapis.com/revoke"

    // OAuth2 configuration
    private let clientId: String
    private let clientSecret: String
    private let redirectUri: String
    private let scope = "https://www.googleapis.com/auth/gmail.readonly"

    // MARK: - Properties

    private var cachedCredentials: GmailCredentials?

    // MARK: - Initialization

    public init(clientId: String, clientSecret: String, redirectUri: String = "http://localhost:8080/oauth2callback") {
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.redirectUri = redirectUri
    }

    // MARK: - Authentication

    /// Start the OAuth2 authentication flow
    /// Opens browser for user consent and waits for callback
    /// - Returns: Gmail credentials with access and refresh tokens
    /// - Throws: AuthenticationError if flow fails
    public func authenticate() async throws -> GmailCredentials {
        // Generate state parameter for CSRF protection
        let state = UUID().uuidString

        // Build authorization URL
        var components = URLComponents(string: authURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "state", value: state)
        ]

        guard let authorizationURL = components.url else {
            throw AuthenticationError.invalidURL
        }

        // Open browser for user consent
        #if os(macOS)
        let workspace = NSWorkspace.shared
        workspace.open(authorizationURL)
        #endif

        // Start local server to receive callback
        let authorizationCode = try await listenForCallback(expectedState: state)

        // Exchange authorization code for tokens
        let credentials = try await exchangeCodeForTokens(code: authorizationCode)

        // Store credentials in Keychain
        try storeCredentials(credentials)

        // Cache credentials
        cachedCredentials = credentials

        return credentials
    }

    /// Get a valid access token, refreshing if necessary
    /// - Returns: Valid access token
    /// - Throws: AuthenticationError if not authenticated or refresh fails
    public func getValidAccessToken() async throws -> String {
        // Try to load cached credentials
        if let cached = cachedCredentials, !cached.isExpired {
            return cached.accessToken
        }

        // Try to load from Keychain
        if let stored = try loadCredentials() {
            if stored.isExpired {
                // Refresh the token
                let refreshed = try await refreshToken(stored.refreshToken)
                try storeCredentials(refreshed)
                cachedCredentials = refreshed
                return refreshed.accessToken
            } else {
                cachedCredentials = stored
                return stored.accessToken
            }
        }

        throw AuthenticationError.notAuthenticated
    }

    /// Disconnect Gmail account
    /// Revokes tokens and clears stored credentials
    /// Note: Does NOT delete email memories from MemoryStore
    public func disconnect() async throws {
        // Try to revoke tokens
        if let credentials = try? loadCredentials() {
            try? await revokeToken(credentials.accessToken)
        }

        // Clear Keychain storage
        try clearCredentials()

        // Clear cache
        cachedCredentials = nil
    }

    /// Check if user is currently authenticated
    public func isAuthenticated() async -> Bool {
        return (try? loadCredentials()) != nil
    }

    /// Get the authenticated user's email address
    public func getUserEmail() async throws -> String? {
        return try Keychain.retrieve(key: userEmailKey, service: keychainService)
    }

    // MARK: - Token Management

    /// Refresh an expired access token using the refresh token
    private func refreshToken(_ refreshToken: String) async throws -> GmailCredentials {
        var request = URLRequest(url: URL(string: tokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "client_id=\(clientId)",
            "client_secret=\(clientSecret)",
            "refresh_token=\(refreshToken)",
            "grant_type=refresh_token"
        ].joined(separator: "&")

        request.httpBody = body.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthenticationError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw AuthenticationError.tokenRefreshFailed(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)

        let expiresAt = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn))

        // Use existing refresh token if new one not provided
        let newRefreshToken = tokenResponse.refreshToken ?? refreshToken

        return GmailCredentials(
            accessToken: tokenResponse.accessToken,
            refreshToken: newRefreshToken,
            expiresAt: expiresAt
        )
    }

    /// Revoke an access token
    private func revokeToken(_ token: String) async throws {
        var components = URLComponents(string: revokeURL)!
        components.queryItems = [URLQueryItem(name: "token", value: token)]

        guard let url = components.url else {
            throw AuthenticationError.invalidURL
        }

        let (_, response) = try await URLSession.shared.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw AuthenticationError.revokeFailed
        }
    }

    // MARK: - OAuth Callback Handling

    /// Listen for OAuth callback on local server
    private func listenForCallback(expectedState: String) async throws -> String {
        // Start a simple HTTP server to receive the callback
        // This is a simplified implementation - in production, use a proper HTTP server

        return try await withCheckedThrowingContinuation { continuation in
            // Create a simple socket server
            let port: UInt16 = 8080

            DispatchQueue.global(qos: .userInitiated).async {
                guard let listener = SocketListener(port: port) else {
                    continuation.resume(throwing: AuthenticationError.callbackServerFailed)
                    return
                }

                // Wait for connection with timeout
                let timeoutDate = Date().addingTimeInterval(120) // 2 minutes

                while Date() < timeoutDate {
                    if let (request, client) = listener.acceptConnection() {
                        // Parse authorization code from request
                        if let (code, state) = self.parseAuthorizationCallback(request: request) {
                            // Verify state parameter
                            guard state == expectedState else {
                                let response = "HTTP/1.1 400 Bad Request\r\n\r\nState mismatch"
                                client.send(data: response.data(using: .utf8)!)
                                client.close()
                                continuation.resume(throwing: AuthenticationError.stateMismatch)
                                listener.close()
                                return
                            }

                            // Send success response to browser
                            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n<html><body><h1>Authentication successful!</h1><p>You can close this window.</p></body></html>"
                            client.send(data: response.data(using: .utf8)!)
                            client.close()

                            continuation.resume(returning: code)
                            listener.close()
                            return
                        } else {
                            let response = "HTTP/1.1 400 Bad Request\r\n\r\nInvalid request"
                            client.send(data: response.data(using: .utf8)!)
                            client.close()
                        }
                    }

                    Thread.sleep(forTimeInterval: 0.1)
                }

                listener.close()
                continuation.resume(throwing: AuthenticationError.callbackTimeout)
            }
        }
    }

    /// Parse authorization code and state from callback request
    nonisolated private func parseAuthorizationCallback(request: String) -> (code: String, state: String)? {
        // Parse GET request for code and state parameters
        let lines = request.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2, parts[0] == "GET" else { return nil }

        let path = parts[1]
        guard let components = URLComponents(string: "http://localhost\(path)") else { return nil }

        let queryItems = components.queryItems ?? []
        guard let code = queryItems.first(where: { $0.name == "code" })?.value,
              let state = queryItems.first(where: { $0.name == "state" })?.value else {
            return nil
        }

        return (code, state)
    }

    // MARK: - Token Exchange

    /// Exchange authorization code for access and refresh tokens
    private func exchangeCodeForTokens(code: String) async throws -> GmailCredentials {
        var request = URLRequest(url: URL(string: tokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "code=\(code)",
            "client_id=\(clientId)",
            "client_secret=\(clientSecret)",
            "redirect_uri=\(redirectUri)",
            "grant_type=authorization_code"
        ].joined(separator: "&")

        request.httpBody = body.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthenticationError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw AuthenticationError.tokenExchangeFailed(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)

        guard let refreshToken = tokenResponse.refreshToken else {
            throw AuthenticationError.missingRefreshToken
        }

        let expiresAt = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn))

        // Optionally fetch user email
        try? await storeUserEmail(accessToken: tokenResponse.accessToken)

        return GmailCredentials(
            accessToken: tokenResponse.accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt
        )
    }

    /// Fetch and store user's email address
    private func storeUserEmail(accessToken: String) async throws {
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/gmail/v1/users/me/profile")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, _) = try await URLSession.shared.data(for: request)

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let email = json["emailAddress"] as? String {
            try Keychain.store(key: userEmailKey, value: email, service: keychainService)
        }
    }

    // MARK: - Keychain Storage

    /// Store credentials in Keychain
    private func storeCredentials(_ credentials: GmailCredentials) throws {
        try Keychain.store(key: accessTokenKey, value: credentials.accessToken, service: keychainService)
        try Keychain.store(key: refreshTokenKey, value: credentials.refreshToken, service: keychainService)

        let expiresAtTimestamp = String(Int(credentials.expiresAt.timeIntervalSince1970))
        try Keychain.store(key: expiresAtKey, value: expiresAtTimestamp, service: keychainService)
    }

    /// Load credentials from Keychain
    private func loadCredentials() throws -> GmailCredentials? {
        guard let accessToken = try Keychain.retrieve(key: accessTokenKey, service: keychainService),
              let refreshToken = try Keychain.retrieve(key: refreshTokenKey, service: keychainService),
              let expiresAtString = try Keychain.retrieve(key: expiresAtKey, service: keychainService),
              let expiresAtTimestamp = Int(expiresAtString) else {
            return nil
        }

        let expiresAt = Date(timeIntervalSince1970: TimeInterval(expiresAtTimestamp))

        return GmailCredentials(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt
        )
    }

    /// Clear all credentials from Keychain
    private func clearCredentials() throws {
        try Keychain.delete(key: accessTokenKey, service: keychainService)
        try Keychain.delete(key: refreshTokenKey, service: keychainService)
        try Keychain.delete(key: expiresAtKey, service: keychainService)
        try Keychain.delete(key: userEmailKey, service: keychainService)
    }
}

// MARK: - Token Response Model

private struct TokenResponse: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Int
    let tokenType: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
    }
}

// MARK: - Authentication Errors

public enum AuthenticationError: Error, LocalizedError {
    case notAuthenticated
    case invalidURL
    case invalidResponse
    case callbackServerFailed
    case callbackTimeout
    case stateMismatch
    case missingRefreshToken
    case tokenExchangeFailed(statusCode: Int)
    case tokenRefreshFailed(statusCode: Int)
    case revokeFailed

    public var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "User is not authenticated with Gmail"
        case .invalidURL:
            return "Invalid OAuth URL"
        case .invalidResponse:
            return "Invalid response from OAuth server"
        case .callbackServerFailed:
            return "Failed to start OAuth callback server"
        case .callbackTimeout:
            return "OAuth callback timeout (2 minutes)"
        case .stateMismatch:
            return "OAuth state parameter mismatch (possible CSRF attack)"
        case .missingRefreshToken:
            return "No refresh token in OAuth response"
        case .tokenExchangeFailed(let statusCode):
            return "Token exchange failed with status code: \(statusCode)"
        case .tokenRefreshFailed(let statusCode):
            return "Token refresh failed with status code: \(statusCode)"
        case .revokeFailed:
            return "Failed to revoke OAuth token"
        }
    }
}

// MARK: - Simple Socket Listener

/// Minimal HTTP server for OAuth callback
private class SocketListener {
    private let socket: Int32

    init?(port: UInt16) {
        #if os(macOS)
        socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)

        guard socket >= 0 else { return nil }

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = INADDR_ANY.bigEndian

        var reuse: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        guard bindResult == 0 else {
            Darwin.close(socket)
            return nil
        }

        guard Darwin.listen(socket, 1) == 0 else {
            Darwin.close(socket)
            return nil
        }
        #else
        return nil
        #endif
    }

    func acceptConnection() -> (request: String, client: SocketClient)? {
        #if os(macOS)
        var addr = sockaddr_in()
        var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)

        let clientSocket = withUnsafeMutablePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.accept(socket, $0, &addrLen)
            }
        }

        guard clientSocket >= 0 else { return nil }

        let client = SocketClient(socket: clientSocket)

        // Read request
        var buffer = [UInt8](repeating: 0, count: 4096)
        let bytesRead = Darwin.read(clientSocket, &buffer, buffer.count)

        guard bytesRead > 0,
              let request = String(bytes: buffer[..<bytesRead], encoding: .utf8) else {
            client.close()
            return nil
        }

        return (request, client)
        #else
        return nil
        #endif
    }

    func close() {
        #if os(macOS)
        Darwin.close(socket)
        #endif
    }
}

/// Simple socket client for sending responses
private class SocketClient {
    private let socket: Int32

    init(socket: Int32) {
        self.socket = socket
    }

    func send(data: Data) {
        #if os(macOS)
        data.withUnsafeBytes { ptr in
            _ = Darwin.write(socket, ptr.baseAddress, data.count)
        }
        #endif
    }

    func close() {
        #if os(macOS)
        Darwin.close(socket)
        #endif
        }
}
