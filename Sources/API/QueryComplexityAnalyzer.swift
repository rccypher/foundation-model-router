import Foundation

/// Analyzes GraphQL query complexity to prevent expensive operations
public struct QueryComplexityAnalyzer {
    private let maxComplexity: Int
    private let fieldCosts: [String: Int] = [
        "getPendingVerifications": 5,
        "getVerificationHistory": 5,
        "getVerificationStats": 3,
        "getVerificationSettings": 1,
        "getRelationship": 2,
        "getRelatedEntities": 8,
        "health": 1,
        "approveRelationship": 3,
        "rejectRelationship": 3,
        "adjustRelationship": 3,
        "skipRelationship": 2,
        "updateVerificationSettings": 2,
        "batchVerify": 10
    ]

    public init(maxComplexity: Int = 100) {
        self.maxComplexity = maxComplexity
    }

    // MARK: - Complexity Analysis

    /// Analyze a GraphQL query string
    public func analyze(query: String) throws -> QueryComplexityResult {
        let parser = GraphQLQueryParser(query: query)
        let complexity = try parser.calculateComplexity(fieldCosts: fieldCosts)

        guard complexity <= maxComplexity else {
            throw QueryComplexityError.queryTooComplex(complexity, maxComplexity)
        }

        return QueryComplexityResult(
            complexity: complexity,
            maxAllowed: maxComplexity,
            estimatedCost: Double(complexity) * 0.01,
            fields: parser.getFields(),
            isWithinBudget: true
        )
    }

    /// Check if a query would exceed complexity budget
    public func willExceedBudget(query: String) -> Bool {
        do {
            let parser = GraphQLQueryParser(query: query)
            let complexity = try parser.calculateComplexity(fieldCosts: fieldCosts)
            return complexity > maxComplexity
        } catch {
            return true
        }
    }

    /// Get cost estimate for a query
    public func estimateCost(query: String) throws -> Double {
        let parser = GraphQLQueryParser(query: query)
        let complexity = try parser.calculateComplexity(fieldCosts: fieldCosts)
        return Double(complexity) * 0.01
    }
}

// MARK: - Query Parser

private struct GraphQLQueryParser {
    private let query: String
    private var fields: Set<String> = []

    init(query: String) {
        self.query = query
    }

    mutating func calculateComplexity(fieldCosts: [String: Int]) throws -> Int {
        var complexity = 0
        let lines = query.split(separator: "\n", omittingEmptySubsequences: true)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Skip comments and definitions
            if trimmed.hasPrefix("#") || trimmed.hasPrefix("query") || trimmed.hasPrefix("mutation") {
                continue
            }

            // Extract field name
            let fieldPattern = "^([a-zA-Z_][a-zA-Z0-9_]*)\\s*"
            if let range = trimmed.range(of: fieldPattern, options: .regularExpression) {
                let fieldName = String(trimmed[range]).trimmingCharacters(in: .whitespaces)
                fields.insert(fieldName)

                if let cost = fieldCosts[fieldName] {
                    complexity += cost
                }
            }

            // Handle parameters
            if trimmed.contains("(") {
                complexity += parseParameters(trimmed)
            }
        }

        return complexity
    }

    private func parseParameters(_ line: String) -> Int {
        var cost = 0

        // Check for limit parameter
        if let limitRange = line.range(of: "limit:\\s*(\\d+)", options: .regularExpression) {
            let limitStr = String(line[limitRange])
            if let limit = Int(limitStr.components(separatedBy: ":").last?.trimmingCharacters(in: .whitespaces) ?? "") {
                cost += min(limit / 10, 5) // Cost increases with limit
            }
        }

        // Check for nested fields
        if line.contains("{") {
            cost += 2
        }

        return cost
    }

    func getFields() -> [String] {
        Array(fields).sorted()
    }
}

// MARK: - Results and Errors

public struct QueryComplexityResult: Codable {
    public let complexity: Int
    public let maxAllowed: Int
    public let estimatedCost: Double
    public let fields: [String]
    public let isWithinBudget: Bool
}

public enum QueryComplexityError: Error {
    case queryTooComplex(Int, Int)
    case invalidQuery(String)
}
