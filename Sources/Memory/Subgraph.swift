//
//  Subgraph.swift
//  Foundation Model Router
//
//  Graph data structure with JSON serialization for context injection.
//  Implements Knowledge Graph Phase 3.
//

import Foundation

// MARK: - Subgraph Model

/// Extract subgraph around an entity with nodes and edges
public struct Subgraph: Codable, Sendable {
    public var centerEntityId: String
    public var nodes: [SubgraphNode]
    public var edges: [SubgraphEdge]
    public var depth: Int // Depth of traversal
    public var maxDepth: Int // Maximum depth attempted
    public var circuitBreakerTriggered: Bool // Did we exceed latency threshold?
    public var incompletionReason: String? // Why the subgraph is partial
    public var generatedAt: Int // Timestamp

    public init(
        centerEntityId: String,
        nodes: [SubgraphNode] = [],
        edges: [SubgraphEdge] = [],
        depth: Int = 0,
        maxDepth: Int = 2,
        circuitBreakerTriggered: Bool = false,
        incompletionReason: String? = nil,
        generatedAt: Int = Int(Date().timeIntervalSince1970)
    ) {
        self.centerEntityId = centerEntityId
        self.nodes = nodes
        self.edges = edges
        self.depth = depth
        self.maxDepth = maxDepth
        self.circuitBreakerTriggered = circuitBreakerTriggered
        self.incompletionReason = incompletionReason
        self.generatedAt = generatedAt
    }

    // MARK: - Computed Properties

    /// Whether the subgraph is complete (didn't hit circuit breaker or depth limit)
    public var isComplete: Bool {
        return !circuitBreakerTriggered && depth >= maxDepth
    }

    /// Total number of connections
    public var connectionCount: Int {
        return edges.count
    }

    /// Node count including center
    public var totalNodeCount: Int {
        return nodes.count + 1 // +1 for center entity
    }

    // MARK: - Serialization

    /// JSON representation for context injection
    public func toJSON() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Format for LLM context
    public func toFormattedContext() -> String {
        var context = "## Knowledge Graph Context\n\n"

        // Center entity
        context += "**Center:** \(centerEntityId)\n"
        context += "**Depth:** \(depth)/\(maxDepth)\n"

        if circuitBreakerTriggered {
            context += "⚠️ **Incomplete:** Circuit breaker triggered at \(depth) levels\n"
        }

        if let reason = incompletionReason {
            context += "⚠️ **Reason:** \(reason)\n"
        }

        // Nodes
        if !nodes.isEmpty {
            context += "\n### Connected Entities (\(nodes.count))\n"
            for node in nodes {
                context += "- **\(node.canonicalName)** (category: \(node.category))"
                if !node.attributes.isEmpty {
                    context += " - \(node.attributes.map { "\($0.key): \($0.value)" }.joined(separator: ", "))"
                }
                context += "\n"
            }
        }

        // Edges
        if !edges.isEmpty {
            context += "\n### Relationships (\(edges.count))\n"
            for edge in edges {
                let confidence = String(format: "%.0f%%", edge.confidence * 100)
                let tier = edge.tier == "hot" ? "🔥" : "❄️"
                context += "- **\(edge.fromName)** \(edge.relationType) **\(edge.toName)** [\(confidence), \(tier)]\n"
            }
        }

        return context
    }
}

// MARK: - Subgraph Node

/// Node in the subgraph (entity)
public struct SubgraphNode: Codable, Sendable {
    public var id: String
    public var canonicalName: String
    public var category: String
    public var attributes: [String: String]
    public var depth: Int // Depth from center entity
    public var connectionCount: Int // Number of connections from this node

    public init(
        id: String,
        canonicalName: String,
        category: String,
        attributes: [String: String] = [:],
        depth: Int = 0,
        connectionCount: Int = 0
    ) {
        self.id = id
        self.canonicalName = canonicalName
        self.category = category
        self.attributes = attributes
        self.depth = depth
        self.connectionCount = connectionCount
    }
}

// MARK: - Subgraph Edge

/// Edge in the subgraph (relationship)
public struct SubgraphEdge: Codable, Sendable {
    public var id: String
    public var fromEntityId: String
    public var fromName: String
    public var toEntityId: String
    public var toName: String
    public var relationType: String
    public var confidence: Double
    public var tier: String
    public var extractionMethod: String

    public init(
        id: String,
        fromEntityId: String,
        fromName: String,
        toEntityId: String,
        toName: String,
        relationType: String,
        confidence: Double,
        tier: String,
        extractionMethod: String
    ) {
        self.id = id
        self.fromEntityId = fromEntityId
        self.fromName = fromName
        self.toEntityId = toEntityId
        self.toName = toName
        self.relationType = relationType
        self.confidence = confidence
        self.tier = tier
        self.extractionMethod = extractionMethod
    }
}
