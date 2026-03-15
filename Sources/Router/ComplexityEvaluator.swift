import Foundation
import Models

/// Evaluates query complexity across multiple dimensions
/// Produces normalized scores (0.0-1.0) for each signal type
public struct ComplexityEvaluator: Sendable {

    // MARK: - Public Interface

    /// Evaluate all complexity signals for a query
    /// Returns signal name → normalized score (0.0-1.0)
    public static func evaluateSignals(
        query: String,
        memoryCount: Int = 0
    ) -> [String: Float] {
        var signals: [String: Float] = [:]

        signals["token_count"] = scoreTokenCount(query)
        signals["code_presence"] = scoreCodePresence(query)
        signals["reasoning_depth"] = scoreReasoningDepth(query)
        signals["domain_markers"] = scoreDomainMarkers(query)
        signals["memory_needs"] = scoreMemoryNeeds(memoryCount)
        signals["output_format"] = scoreOutputFormat(query)

        return signals
    }

    // MARK: - Signal Scoring Functions

    /// Score based on estimated token count
    /// FR-015: < 50 → Tier 1, 50-200 → Tier 2, 200-800 → Tier 3, 800+ → Tier 4
    private static func scoreTokenCount(_ query: String) -> Float {
        let estimatedTokens = estimateTokenCount(query)

        // Normalized scoring with smooth transitions
        switch estimatedTokens {
        case 0..<50:
            return Float(estimatedTokens) / 50.0 * 0.25
        case 50..<200:
            return 0.25 + (Float(estimatedTokens - 50) / 150.0 * 0.25)
        case 200..<800:
            return 0.50 + (Float(estimatedTokens - 200) / 600.0 * 0.25)
        default:
            return min(0.75 + (Float(estimatedTokens - 800) / 1000.0 * 0.25), 1.0)
        }
    }

    /// Score based on code presence and complexity
    /// FR-015: None → Tier 1, Basic explanation → Tier 2, Generation/refactor → Tier 3, Architecture → Tier 4
    private static func scoreCodePresence(_ query: String) -> Float {
        let lowercased = query.lowercased()
        var score: Float = 0.0

        // Code block markers
        if query.contains("```") || query.contains("    ") {
            score = max(score, 0.6)
        }

        // Code generation keywords
        let generationKeywords = ["write code", "generate", "implement", "create function", "build", "develop"]
        if generationKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.7)
        }

        // Refactoring/architecture keywords
        let architectureKeywords = ["refactor", "architecture", "design pattern", "optimize", "restructure", "migrate"]
        if architectureKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.85)
        }

        // Language-specific markers
        let languageKeywords = ["swift", "python", "javascript", "rust", "go", "java", "c++", "typescript"]
        if languageKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.5)
        }

        // Code explanation (lower tier)
        let explanationKeywords = ["explain this code", "what does", "how does this work"]
        if explanationKeywords.contains(where: { lowercased.contains($0) }) && score < 0.5 {
            score = max(score, 0.3)
        }

        return score
    }

    /// Score based on reasoning depth required
    /// FR-015: Factual → Tier 1, Linear → Tier 2, Multi-step → Tier 3, Nuanced/expert → Tier 4
    private static func scoreReasoningDepth(_ query: String) -> Float {
        let lowercased = query.lowercased()
        var score: Float = 0.0

        // Multi-step reasoning indicators
        let multiStepKeywords = ["analyze", "compare", "evaluate", "assess", "why", "how", "explain"]
        let multiStepCount = multiStepKeywords.filter { lowercased.contains($0) }.count
        score = max(score, Float(multiStepCount) * 0.15)

        // Expert reasoning indicators
        let expertKeywords = ["strategic", "complex", "nuanced", "trade-off", "implication", "consequence"]
        if expertKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.75)
        }

        // Mathematical reasoning
        let mathKeywords = ["calculate", "solve", "prove", "derive", "optimize", "equation", "formula"]
        if mathKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.6)
        }

        // Question complexity (multiple questions or conditional logic)
        let questionMarks = query.filter { $0 == "?" }.count
        if questionMarks > 1 {
            score = max(score, 0.5)
        }

        // Conditional/hypothetical reasoning
        if lowercased.contains("if") && lowercased.contains("then") {
            score = max(score, 0.6)
        }

        return min(score, 1.0)
    }

    /// Score based on specialized domain markers
    /// FR-015: None → Tier 1, Mild → Tier 2, Technical/professional → Tier 3, Legal/medical/financial → Tier 4
    private static func scoreDomainMarkers(_ query: String) -> Float {
        let lowercased = query.lowercased()
        var score: Float = 0.0

        // High-stakes domains (hard floor per Section 3.6)
        let sensitiveDomains = ["legal", "contract", "liability", "medical", "diagnosis", "prescription",
                                "financial", "investment", "regulatory", "compliance", "hipaa", "gdpr"]
        if sensitiveDomains.contains(where: { lowercased.contains($0) }) {
            return 0.9 // Strong signal for Tier 3+ floor
        }

        // Technical/professional domains
        let technicalDomains = ["api", "database", "infrastructure", "security", "authentication",
                                "encryption", "scalability", "performance", "deployment"]
        if technicalDomains.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.6)
        }

        // Business/professional domains
        let professionalDomains = ["strategy", "market", "business model", "revenue", "customer", "stakeholder"]
        if professionalDomains.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.5)
        }

        return score
    }

    /// Score based on memory retrieval results
    /// FR-015: None → Tier 1, 1-2 facts → Tier 2, Hybrid RAG → Tier 3, Full history → Tier 4
    /// FR-024: High memory count (5+) exerts upward pressure on tier selection
    private static func scoreMemoryNeeds(_ memoryCount: Int) -> Float {
        switch memoryCount {
        case 0:
            return 0.0
        case 1...2:
            return 0.3
        case 3...4:
            return 0.5
        case 5...10:
            return 0.7
        default:
            return 0.9
        }
    }

    /// Score based on expected output format complexity
    /// FR-015: Short answer → Tier 1, Short-form prose → Tier 2, Structured doc → Tier 3, Long-form → Tier 4
    private static func scoreOutputFormat(_ query: String) -> Float {
        let lowercased = query.lowercased()
        var score: Float = 0.0

        // Long-form output indicators
        let longFormKeywords = ["comprehensive", "detailed", "in-depth", "thorough", "complete analysis"]
        if longFormKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.8)
        }

        // Structured output indicators
        let structuredKeywords = ["list", "steps", "outline", "document", "report", "summary"]
        if structuredKeywords.contains(where: { lowercased.contains($0) }) {
            score = max(score, 0.6)
        }

        // Short answer indicators
        let shortKeywords = ["what is", "define", "quick", "briefly"]
        if shortKeywords.contains(where: { lowercased.contains($0) }) && score < 0.3 {
            score = 0.2
        }

        // Query length as proxy for expected output length
        let estimatedTokens = estimateTokenCount(query)
        if estimatedTokens > 300 {
            score = max(score, 0.5)
        }

        return score
    }

    // MARK: - Helper Functions

    /// Estimate token count from text
    /// Rough approximation: ~1.3 tokens per word for English
    private static func estimateTokenCount(_ text: String) -> Int {
        let words = text.split(whereSeparator: \.isWhitespace).count
        return Int(Float(words) * 1.3)
    }

    /// Detect if query has ambiguous or multi-part structure
    public static func hasAmbiguousStructure(_ query: String) -> Bool {
        // Multiple sentences with conjunctions
        let sentences = query.components(separatedBy: CharacterSet(charactersIn: ".!?"))
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

        if sentences.count > 2 {
            let lowercased = query.lowercased()
            let complexConnectors = ["however", "although", "whereas", "on the other hand", "alternatively"]
            if complexConnectors.contains(where: { lowercased.contains($0) }) {
                return true
            }
        }

        // Multiple questions
        let questionMarks = query.filter { $0 == "?" }.count
        if questionMarks >= 2 {
            return true
        }

        return false
    }

    /// Detect query type for classification
    public static func detectQueryType(_ query: String) -> QueryType {
        let lowercased = query.lowercased()

        // Code query detection
        if query.contains("```") ||
           ["write code", "generate", "implement", "function", "class", "method"]
            .contains(where: { lowercased.contains($0) }) {
            return .code
        }

        // Reasoning query detection
        if ["analyze", "compare", "why", "how", "evaluate", "explain"]
            .contains(where: { lowercased.contains($0) }) {
            return .reasoning
        }

        // Creative query detection
        if ["write", "create", "story", "poem", "creative", "imagine"]
            .contains(where: { lowercased.contains($0) }) &&
           !lowercased.contains("code") {
            return .creative
        }

        // Default to factual
        return .factual
    }
}

/// Query type classification
public enum QueryType: String, Sendable {
    case factual
    case reasoning
    case creative
    case code
}
