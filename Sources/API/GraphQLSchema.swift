import Foundation

/// GraphQL Schema definitions for the Foundation Model Router
/// Supports queries, mutations, and subscriptions for verification workflows
public struct GraphQLSchema {
    public static let schema = """
    # Foundation Model Router GraphQL API

    schema {
        query: Query
        mutation: Mutation
        subscription: Subscription
    }

    """

    /// Complete type definitions
    public static let typeDefinitions = """
    \(schema)

    # Queries for reading verification data
    type Query {
        getPendingVerifications(limit: Int = 50, offset: Int = 0, filter: VerificationFilter): [VerificationItem!]!
        getVerificationHistory(limit: Int = 50, offset: Int = 0): [VerificationResult!]!
        getVerificationStats: VerificationStats!
        getVerificationSettings: VerificationSettings!
        getRelationship(id: String!): Relationship
        getRelatedEntities(entityId: String!, limit: Int = 20): [RelationshipEdge!]!
        health: HealthStatus!
    }

    type Mutation {
        approveRelationship(id: String!, note: String): VerificationResult!
        rejectRelationship(id: String!, note: String): VerificationResult!
        adjustRelationship(id: String!, confidence: Float!, note: String): VerificationResult!
        skipRelationship(id: String!): VerificationResult!
        updateVerificationSettings(settings: VerificationSettingsInput!): VerificationSettings!
        batchVerify(operations: [BatchVerificationOperation!]!): [VerificationResult!]!
    }

    type Subscription {
        onVerificationUpdate(filter: VerificationFilter): VerificationUpdateEvent!
        onSettingsChange: VerificationSettings!
    }

    type VerificationItem {
        id: String!
        relationshipId: String!
        sourceEntityId: String!
        targetEntityId: String!
        sourceEntityName: String
        targetEntityName: String
        relationshipType: String!
        confidence: Float!
        confidenceLevel: ConfidenceLevel!
        extractionMethod: String!
        extractedContext: String
        createdAt: Int!
        createdAtISO: String!
    }

    type Relationship {
        id: String!
        fromEntityId: String!
        toEntityId: String!
        relationType: String!
        confidence: Double!
        extractionMethod: String!
        isVerified: Boolean!
        verificationStatus: VerificationStatus
        createdAt: Int!
        updatedAt: Int!
        notes: String
        costEstimate: Float
    }

    type RelationshipEdge {
        id: String!
        targetEntityId: String!
        targetEntityName: String
        relationshipType: String!
        confidence: Float!
        isVerified: Boolean!
    }

    type VerificationResult {
        relationshipId: String!
        action: VerificationAction!
        adjustedConfidence: Float
        userNote: String
        timestamp: Int!
        timestampISO: String!
        success: Boolean!
        message: String
    }

    type VerificationStats {
        totalPending: Int!
        totalVerified: Int!
        approvalRate: Float!
        avgConfidenceApproved: Float!
        avgConfidenceRejected: Float!
        verificationsByType: [VerificationTypeStat!]!
    }

    type VerificationTypeStat {
        relationType: String!
        count: Int!
        approvalRate: Float!
        avgConfidence: Float!
    }

    type VerificationSettings {
        minConfidenceThreshold: Float!
        autoApproveAboveThreshold: Boolean!
        notifyOnNewVerifications: Boolean!
        batchSize: Int!
        enableComplexityAnalysis: Boolean!
        maxQueryComplexity: Int!
    }

    type HealthStatus {
        status: String!
        timestamp: Int!
        version: String!
        uptime: Int!
        memoryUsage: Float!
        cacheHitRate: Float!
    }

    type VerificationUpdateEvent {
        type: String!
        item: VerificationItem!
        timestamp: Int!
    }

    input VerificationFilter {
        relationshipType: String
        confidenceRange: ConfidenceRange
        extractionMethod: String
        createdAfter: Int
        createdBefore: Int
    }

    input ConfidenceRange {
        min: Float
        max: Float
    }

    input VerificationSettingsInput {
        minConfidenceThreshold: Float
        autoApproveAboveThreshold: Boolean
        notifyOnNewVerifications: Boolean
        batchSize: Int
        enableComplexityAnalysis: Boolean
        maxQueryComplexity: Int
    }

    input BatchVerificationOperation {
        relationshipId: String!
        action: VerificationAction!
        confidence: Float
        note: String
    }

    enum ConfidenceLevel {
        HIGH
        MEDIUM
        LOW
    }

    enum VerificationStatus {
        PENDING
        APPROVED
        REJECTED
        CORRECTED
        SKIPPED
    }

    enum VerificationAction {
        APPROVE
        REJECT
        ADJUST_CONFIDENCE
        SKIP
    }
    """
}

public struct GraphQLRequest: Codable {
    public let query: String
    public let operationName: String?
    public let variables: [String: AnyCodable]?

    public init(
        query: String,
        operationName: String? = nil,
        variables: [String: AnyCodable]? = nil
    ) {
        self.query = query
        self.operationName = operationName
        self.variables = variables
    }
}

public struct GraphQLResponse<T: Codable>: Codable {
    public let data: T?
    public let errors: [GraphQLError]?
    public let extensions: Extensions?

    public struct Extensions: Codable {
        public let complexity: Int?
        public let executionTime: Double?
        public let cacheStatus: String?
        public let traceId: String?

        public init(
            complexity: Int? = nil,
            executionTime: Double? = nil,
            cacheStatus: String? = nil,
            traceId: String? = nil
        ) {
            self.complexity = complexity
            self.executionTime = executionTime
            self.cacheStatus = cacheStatus
            self.traceId = traceId
        }
    }
}

public struct GraphQLError: Codable, Error {
    public let message: String
    public let locations: [ErrorLocation]?
    public let path: [AnyCodable]?
    public let extensions: ErrorExtensions?

    public struct ErrorLocation: Codable {
        public let line: Int
        public let column: Int
    }

    public struct ErrorExtensions: Codable {
        public let code: String?
        public let details: String?
    }
}

public enum AnyCodable: Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AnyCodable])
    case object([String: AnyCodable])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let double = try? container.decode(Double.self) {
            self = .double(double)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([AnyCodable].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: AnyCodable].self) {
            self = .object(object)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode AnyCodable"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let bool):
            try container.encode(bool)
        case .int(let int):
            try container.encode(int)
        case .double(let double):
            try container.encode(double)
        case .string(let string):
            try container.encode(string)
        case .array(let array):
            try container.encode(array)
        case .object(let object):
            try container.encode(object)
        }
    }
}
