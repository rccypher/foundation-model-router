import Foundation

/// Main GraphQL API handler that coordinates all operations
public actor GraphQLAPIHandler {
    private let queryResolvers: QueryResolvers
    private let mutationResolvers: MutationResolvers
    private let cache: ResponseCache
    private let logger: RequestLogger
    private let auth: AuthenticationMiddleware
    private let rateLimiter: RateLimiter
    private let complexityAnalyzer: QueryComplexityAnalyzer
    private let webhookDispatcher: WebhookDispatcher

    public init(
        verificationManager: VerificationManager,
        apiKeys: [String],
        jwtSecret: String
    ) {
        self.cache = ResponseCache()
        self.logger = RequestLogger()
        self.rateLimiter = RateLimiter(logger: logger)
        self.complexityAnalyzer = QueryComplexityAnalyzer()
        self.webhookDispatcher = WebhookDispatcher()

        self.queryResolvers = QueryResolvers(
            verificationManager: verificationManager,
            cache: cache,
            logger: logger,
            complexityAnalyzer: complexityAnalyzer
        )

        self.mutationResolvers = MutationResolvers(
            verificationManager: verificationManager,
            cache: cache,
            logger: logger,
            webhookDispatcher: webhookDispatcher
        )

        self.auth = AuthenticationMiddleware(
            validApiKeys: apiKeys,
            jwtSecret: jwtSecret,
            logger: logger,
            rateLimiter: rateLimiter
        )
    }

    // MARK: - API Entry Points

    /// Handle GraphQL query request
    public func handleQuery(
        query: String,
        variables: [String: AnyCodable]? = nil,
        authHeader: String? = nil
    ) async throws -> GraphQLResponse<AnyCodable> {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            // Authenticate
            guard let authHeader = authHeader else {
                throw AuthenticationError.missingCredentials
            }

            let authContext = try await authenticateRequest(authHeader, traceId: traceId)

            // Analyze complexity
            let complexity = try complexityAnalyzer.analyze(query: query)

            // Parse and execute query
            let result = try await executeQuery(
                query: query,
                variables: variables,
                traceId: traceId
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logQueryResolution(
                traceId: traceId,
                query: String(query.prefix(50)),
                duration: duration,
                itemCount: 1
            )

            var response = result
            response.extensions?.complexity = complexity.complexity

            return response
        } catch {
            return buildErrorResponse(error: error, traceId: traceId)
        }
    }

    /// Handle GraphQL mutation request
    public func handleMutation(
        query: String,
        variables: [String: AnyCodable]? = nil,
        authHeader: String? = nil
    ) async throws -> GraphQLResponse<AnyCodable> {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            // Authenticate
            guard let authHeader = authHeader else {
                throw AuthenticationError.missingCredentials
            }

            let authContext = try await authenticateRequest(authHeader, traceId: traceId)

            // Check write permission
            guard auth.hasPermission(authContext, permission: "write") else {
                throw AuthenticationError.invalidJWT("Write permission required")
            }

            // Parse and execute mutation
            let result = try await executeMutation(
                query: query,
                variables: variables,
                traceId: traceId
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: String(query.prefix(50)),
                duration: duration,
                success: true
            )

            return result
        } catch {
            return buildErrorResponse(error: error, traceId: traceId)
        }
    }

    /// Subscribe to webhook events
    public func subscribe(
        endpoint: URL,
        eventTypes: [String]
    ) -> String {
        await webhookDispatcher.subscribe(endpoint: endpoint, eventTypes: eventTypes)
    }

    /// Unsubscribe from webhook events
    public func unsubscribe(subscriptionId: String) {
        await webhookDispatcher.unsubscribe(id: subscriptionId)
    }

    /// Get API health status
    public func getHealth() async -> HealthStatusResponse {
        await queryResolvers.resolveHealth()
    }

    /// Get performance statistics
    public func getStats() async -> PerformanceStats {
        await logger.getPerformanceStats()
    }

    /// Get cache statistics
    public func getCacheStats() async -> CacheStats {
        await cache.getStats()
    }

    /// Clear cache
    public func clearCache() async {
        await cache.clear()
    }

    // MARK: - Private Helpers

    private func authenticateRequest(_ authHeader: String, traceId: String) async throws -> AuthContext {
        let trimmed = authHeader.trimmingCharacters(in: .whitespaces)

        // Check for Bearer token (JWT)
        if trimmed.hasPrefix("Bearer ") {
            let token = String(trimmed.dropFirst(7))
            return try await auth.authenticateWithJWT(token: token, traceId: traceId)
        }

        // Check for API Key
        if trimmed.hasPrefix("X-API-Key ") {
            let key = String(trimmed.dropFirst(10))
            return try await auth.authenticateWithAPIKey(apiKey: key, traceId: traceId)
        }

        throw AuthenticationError.missingCredentials
    }

    private func executeQuery(
        query: String,
        variables: [String: AnyCodable]?,
        traceId: String
    ) async throws -> GraphQLResponse<AnyCodable> {
        // Parse query to determine operation
        let normalized = query.lowercased()

        if normalized.contains("getpendingverifications") {
            let limit = extractIntVariable(variables, key: "limit") ?? 50
            let offset = extractIntVariable(variables, key: "offset") ?? 0
            let items = try await queryResolvers.resolvePendingVerifications(
                limit: limit,
                offset: offset
            )
            return GraphQLResponse(
                data: AnyCodable.array(
                    items.map { AnyCodable.object(convertToAnyCodableDict($0)) }
                ),
                errors: nil,
                extensions: GraphQLResponse<AnyCodable>.Extensions(
                    complexity: 5,
                    executionTime: 0.05,
                    cacheStatus: "miss"
                )
            )
        } else if normalized.contains("getverificationstats") {
            let stats = try await queryResolvers.resolveVerificationStats()
            return GraphQLResponse(
                data: AnyCodable.object(convertToAnyCodableDict(stats)),
                errors: nil,
                extensions: GraphQLResponse<AnyCodable>.Extensions(
                    complexity: 3,
                    executionTime: 0.02,
                    cacheStatus: "miss"
                )
            )
        } else if normalized.contains("health") {
            let health = await queryResolvers.resolveHealth()
            return GraphQLResponse(
                data: AnyCodable.object(convertToAnyCodableDict(health)),
                errors: nil,
                extensions: GraphQLResponse<AnyCodable>.Extensions(
                    complexity: 1,
                    executionTime: 0.001,
                    cacheStatus: "hit"
                )
            )
        }

        throw GraphQLResolverError.queryExecutionFailed("Unknown query")
    }

    private func executeMutation(
        query: String,
        variables: [String: AnyCodable]?,
        traceId: String
    ) async throws -> GraphQLResponse<AnyCodable> {
        let normalized = query.lowercased()

        if normalized.contains("approverelationship") {
            let id = extractStringVariable(variables, key: "id") ?? ""
            let note = extractStringVariable(variables, key: "note")
            let result = try await mutationResolvers.resolveApproveRelationship(id: id, note: note)
            return GraphQLResponse(
                data: AnyCodable.object(convertToAnyCodableDict(result)),
                errors: nil,
                extensions: GraphQLResponse<AnyCodable>.Extensions(
                    complexity: 3,
                    executionTime: 0.05
                )
            )
        } else if normalized.contains("rejectrelationship") {
            let id = extractStringVariable(variables, key: "id") ?? ""
            let note = extractStringVariable(variables, key: "note")
            let result = try await mutationResolvers.resolveRejectRelationship(id: id, note: note)
            return GraphQLResponse(
                data: AnyCodable.object(convertToAnyCodableDict(result)),
                errors: nil,
                extensions: GraphQLResponse<AnyCodable>.Extensions(
                    complexity: 3,
                    executionTime: 0.05
                )
            )
        }

        throw GraphQLResolverError.queryExecutionFailed("Unknown mutation")
    }

    private func buildErrorResponse(error: Error, traceId: String) -> GraphQLResponse<AnyCodable> {
        let graphQLError = GraphQLError(
            message: error.localizedDescription,
            locations: nil,
            path: nil,
            extensions: GraphQLError.ErrorExtensions(
                code: "INTERNAL_ERROR",
                details: traceId
            )
        )

        return GraphQLResponse(
            data: nil,
            errors: [graphQLError],
            extensions: GraphQLResponse<AnyCodable>.Extensions(traceId: traceId)
        )
    }

    // MARK: - Variable Extraction

    private func extractStringVariable(_ variables: [String: AnyCodable]?, key: String) -> String? {
        guard let variables = variables else { return nil }
        if case .string(let value) = variables[key] {
            return value
        }
        return nil
    }

    private func extractIntVariable(_ variables: [String: AnyCodable]?, key: String) -> Int? {
        guard let variables = variables else { return nil }
        if case .int(let value) = variables[key] {
            return value
        }
        return nil
    }

    private func convertToAnyCodableDict<T: Encodable>(_ value: T) -> [String: AnyCodable] {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        do {
            let data = try encoder.encode(value)
            if let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                return convertToAnyCodableDict(dict)
            }
        } catch {
            return [:]
        }
        return [:]
    }

    private func convertToAnyCodableDict(_ dict: [String: Any]) -> [String: AnyCodable] {
        var result: [String: AnyCodable] = [:]
        for (key, value) in dict {
            if let stringValue = value as? String {
                result[key] = .string(stringValue)
            } else if let intValue = value as? Int {
                result[key] = .int(intValue)
            } else if let doubleValue = value as? Double {
                result[key] = .double(doubleValue)
            } else if let boolValue = value as? Bool {
                result[key] = .bool(boolValue)
            } else {
                result[key] = .null
            }
        }
        return result
    }
}
