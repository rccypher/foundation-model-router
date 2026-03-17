import Foundation

/// Mutation resolvers for GraphQL schema
public struct MutationResolvers {
    private let verificationManager: VerificationManager
    private let cache: ResponseCache
    private let logger: RequestLogger
    private let webhookDispatcher: WebhookDispatcher

    public init(
        verificationManager: VerificationManager,
        cache: ResponseCache,
        logger: RequestLogger,
        webhookDispatcher: WebhookDispatcher
    ) {
        self.verificationManager = verificationManager
        self.cache = cache
        self.logger = logger
        self.webhookDispatcher = webhookDispatcher
    }

    // MARK: - Mutation Execution

    /// Resolve approveRelationship mutation
    public func resolveApproveRelationship(
        id: String,
        note: String? = nil
    ) async throws -> VerificationResultResponse {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            try await verificationManager.approveRelationship(id: id, note: note)

            let result = VerificationResultResponse(
                relationshipId: id,
                action: "APPROVE",
                adjustedConfidence: nil,
                userNote: note,
                timestamp: Int(Date().timeIntervalSince1970),
                timestampISO: ISO8601DateFormatter().string(from: Date()),
                success: true,
                message: "Relationship approved successfully"
            )

            // Invalidate cache
            await cache.invalidatePattern("pending_verifications_*")
            await cache.invalidatePattern("verification_history_*")
            await cache.invalidatePattern("relationship_\(id)")

            // Dispatch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "relationship.approved",
                    payload: ["relationshipId": id, "note": note ?? ""],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "approveRelationship",
                duration: duration,
                success: true
            )

            return result
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "approveRelationship")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    /// Resolve rejectRelationship mutation
    public func resolveRejectRelationship(
        id: String,
        note: String? = nil
    ) async throws -> VerificationResultResponse {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            try await verificationManager.rejectRelationship(id: id, note: note)

            let result = VerificationResultResponse(
                relationshipId: id,
                action: "REJECT",
                adjustedConfidence: nil,
                userNote: note,
                timestamp: Int(Date().timeIntervalSince1970),
                timestampISO: ISO8601DateFormatter().string(from: Date()),
                success: true,
                message: "Relationship rejected successfully"
            )

            // Invalidate cache
            await cache.invalidatePattern("pending_verifications_*")
            await cache.invalidatePattern("verification_history_*")
            await cache.invalidatePattern("relationship_\(id)")

            // Dispatch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "relationship.rejected",
                    payload: ["relationshipId": id, "note": note ?? ""],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "rejectRelationship",
                duration: duration,
                success: true
            )

            return result
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "rejectRelationship")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    /// Resolve adjustRelationship mutation
    public func resolveAdjustRelationship(
        id: String,
        confidence: Float,
        note: String? = nil
    ) async throws -> VerificationResultResponse {
        let traceId = UUID().uuidString
        let startTime = Date()

        // Validate confidence
        guard confidence >= 0.0 && confidence <= 1.0 else {
            throw GraphQLResolverError.invalidArguments("Confidence must be between 0.0 and 1.0")
        }

        do {
            try await verificationManager.adjustRelationship(
                id: id,
                newConfidence: Double(confidence),
                note: note
            )

            let result = VerificationResultResponse(
                relationshipId: id,
                action: "ADJUST_CONFIDENCE",
                adjustedConfidence: confidence,
                userNote: note,
                timestamp: Int(Date().timeIntervalSince1970),
                timestampISO: ISO8601DateFormatter().string(from: Date()),
                success: true,
                message: "Relationship confidence adjusted successfully"
            )

            // Invalidate cache
            await cache.invalidatePattern("pending_verifications_*")
            await cache.invalidatePattern("verification_history_*")
            await cache.invalidatePattern("relationship_\(id)")

            // Dispatch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "relationship.adjusted",
                    payload: [
                        "relationshipId": id,
                        "newConfidence": String(confidence),
                        "note": note ?? ""
                    ],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "adjustRelationship",
                duration: duration,
                success: true
            )

            return result
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "adjustRelationship")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    /// Resolve skipRelationship mutation
    public func resolveSkipRelationship(id: String) async throws -> VerificationResultResponse {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            try await verificationManager.skipRelationship(id: id)

            let result = VerificationResultResponse(
                relationshipId: id,
                action: "SKIP",
                adjustedConfidence: nil,
                userNote: nil,
                timestamp: Int(Date().timeIntervalSince1970),
                timestampISO: ISO8601DateFormatter().string(from: Date()),
                success: true,
                message: "Relationship skipped successfully"
            )

            // Invalidate cache
            await cache.invalidatePattern("pending_verifications_*")
            await cache.invalidatePattern("relationship_\(id)")

            // Dispatch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "relationship.skipped",
                    payload: ["relationshipId": id],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "skipRelationship",
                duration: duration,
                success: true
            )

            return result
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "skipRelationship")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    /// Resolve updateVerificationSettings mutation
    public func resolveUpdateVerificationSettings(
        minConfidenceThreshold: Float? = nil,
        autoApproveAboveThreshold: Bool? = nil,
        notifyOnNewVerifications: Bool? = nil,
        batchSize: Int? = nil,
        enableComplexityAnalysis: Bool? = nil,
        maxQueryComplexity: Int? = nil
    ) async throws -> VerificationSettingsResponse {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            let updatedSettings = try await verificationManager.updateSettings(
                minConfidenceThreshold: minConfidenceThreshold.map { Double($0) },
                autoApproveAboveThreshold: autoApproveAboveThreshold,
                notifyOnNewVerifications: notifyOnNewVerifications,
                batchSize: batchSize,
                enableComplexityAnalysis: enableComplexityAnalysis,
                maxQueryComplexity: maxQueryComplexity
            )

            let response = VerificationSettingsResponse(
                minConfidenceThreshold: Float(updatedSettings.minConfidenceThreshold),
                autoApproveAboveThreshold: updatedSettings.autoApproveAboveThreshold,
                notifyOnNewVerifications: updatedSettings.notifyOnNewVerifications,
                batchSize: updatedSettings.batchSize,
                enableComplexityAnalysis: updatedSettings.enableComplexityAnalysis,
                maxQueryComplexity: updatedSettings.maxQueryComplexity
            )

            // Invalidate cache
            await cache.invalidatePattern("verification_settings")

            // Dispatch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "settings.updated",
                    payload: [:],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "updateVerificationSettings",
                duration: duration,
                success: true
            )

            return response
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "updateVerificationSettings")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    /// Resolve batchVerify mutation
    public func resolveBatchVerify(
        operations: [BatchVerificationOperation]
    ) async throws -> [VerificationResultResponse] {
        let traceId = UUID().uuidString
        let startTime = Date()

        do {
            var results: [VerificationResultResponse] = []

            for operation in operations {
                let result = try await processBatchOperation(operation, traceId: traceId)
                results.append(result)
            }

            // Invalidate cache
            await cache.invalidatePattern("pending_verifications_*")
            await cache.invalidatePattern("verification_history_*")

            // Dispatch batch webhook
            await webhookDispatcher.dispatch(
                event: WebhookEvent(
                    type: "batch.verified",
                    payload: ["count": String(operations.count)],
                    timestamp: Int(Date().timeIntervalSince1970)
                )
            )

            let duration = Date().timeIntervalSince(startTime)
            await logger.logMutationExecution(
                traceId: traceId,
                mutation: "batchVerify",
                duration: duration,
                success: true,
                itemCount: operations.count
            )

            return results
        } catch {
            await logger.logError(traceId: traceId, error: error, mutation: "batchVerify")
            throw GraphQLResolverError.queryExecutionFailed(error.localizedDescription)
        }
    }

    // MARK: - Private Helpers

    private func processBatchOperation(
        _ operation: BatchVerificationOperation,
        traceId: String
    ) async throws -> VerificationResultResponse {
        switch operation.action.lowercased() {
        case "approve":
            return try await resolveApproveRelationship(
                id: operation.relationshipId,
                note: operation.note
            )
        case "reject":
            return try await resolveRejectRelationship(
                id: operation.relationshipId,
                note: operation.note
            )
        case "adjust_confidence":
            guard let confidence = operation.confidence else {
                throw GraphQLResolverError.invalidArguments("Confidence required for adjustment")
            }
            return try await resolveAdjustRelationship(
                id: operation.relationshipId,
                confidence: confidence,
                note: operation.note
            )
        case "skip":
            return try await resolveSkipRelationship(id: operation.relationshipId)
        default:
            throw GraphQLResolverError.invalidArguments("Unknown action: \(operation.action)")
        }
    }
}

// MARK: - Supporting Types

public struct BatchVerificationOperation: Codable {
    public let relationshipId: String
    public let action: String
    public let confidence: Float?
    public let note: String?
}

public struct WebhookEvent: Codable {
    public let type: String
    public let payload: [String: String]
    public let timestamp: Int
}
