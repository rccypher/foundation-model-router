import XCTest
@testable import Router

/// Unit tests for ComplexityEvaluator signal scoring
/// Verifies FR-015 signal classification accuracy
final class ComplexityEvaluatorTests: XCTestCase {

    // MARK: - Token Count Tests

    func testTokenCount_ShortQuery() {
        let signals = ComplexityEvaluator.evaluateSignals(query: "Hello world")
        let score = signals["token_count"] ?? 0.0

        XCTAssertLessThan(score, 0.25, "Short query should score low on token count")
    }

    func testTokenCount_MediumQuery() {
        let query = String(repeating: "word ", count: 100) // ~130 tokens

        let signals = ComplexityEvaluator.evaluateSignals(query: query)
        let score = signals["token_count"] ?? 0.0

        XCTAssertGreaterThan(score, 0.25, "Medium query should score in Tier 2 range")
        XCTAssertLessThan(score, 0.50, "Should not reach Tier 3 range")
    }

    func testTokenCount_LongQuery() {
        let query = String(repeating: "word ", count: 500) // ~650 tokens

        let signals = ComplexityEvaluator.evaluateSignals(query: query)
        let score = signals["token_count"] ?? 0.0

        XCTAssertGreaterThan(score, 0.50, "Long query should score in Tier 3+ range")
    }

    func testTokenCount_VeryLongQuery() {
        let query = String(repeating: "word ", count: 1000) // ~1300 tokens

        let signals = ComplexityEvaluator.evaluateSignals(query: query)
        let score = signals["token_count"] ?? 0.0

        XCTAssertGreaterThan(score, 0.75, "Very long query should score in Tier 4 range")
    }

    // MARK: - Code Presence Tests

    func testCodePresence_NoCode() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is the capital of France?"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertLessThan(score, 0.2, "Non-code query should score very low")
    }

    func testCodePresence_CodeBlock() {
        let query = """
        Here is my code:
        ```swift
        func hello() {
            print("Hello")
        }
        ```
        """

        let signals = ComplexityEvaluator.evaluateSignals(query: query)
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.5, "Code block should score high")
    }

    func testCodePresence_GenerationRequest() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Write code to implement a binary search algorithm"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.6, "Code generation request should score high")
    }

    func testCodePresence_ArchitectureDesign() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Design the architecture for a distributed system with microservices"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.7, "Architecture design should score very high")
    }

    func testCodePresence_RefactoringRequest() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Refactor this code to use async/await patterns"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.7, "Refactoring request should score high")
    }

    func testCodePresence_CodeExplanation() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Explain this code to me"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.2, "Code explanation should score moderately")
        XCTAssertLessThan(score, 0.6, "But lower than generation")
    }

    func testCodePresence_LanguageSpecific() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "How do Swift generics work?"
        )
        let score = signals["code_presence"] ?? 0.0

        XCTAssertGreaterThan(score, 0.3, "Language-specific query should score moderately")
    }

    // MARK: - Reasoning Depth Tests

    func testReasoningDepth_SimpleFactual() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is the capital of France?"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertLessThan(score, 0.3, "Simple factual query should score low")
    }

    func testReasoningDepth_Analysis() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Analyze the trade-offs between REST and GraphQL APIs"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.4, "Analysis query should score medium-high")
    }

    func testReasoningDepth_Comparison() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Compare and evaluate Docker vs Kubernetes for this use case"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.4, "Comparison query should score medium-high")
    }

    func testReasoningDepth_ExpertReasoning() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What are the strategic implications and trade-offs of this nuanced decision?"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.7, "Expert reasoning query should score very high")
    }

    func testReasoningDepth_MathematicalReasoning() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Calculate and prove the optimal solution to this equation"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.6, "Mathematical reasoning should score high")
    }

    func testReasoningDepth_MultipleQuestions() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is X? Why is Y? How does Z work?"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.4, "Multiple questions should score medium")
    }

    func testReasoningDepth_ConditionalLogic() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "If we choose option A, then what happens to B and C?"
        )
        let score = signals["reasoning_depth"] ?? 0.0

        XCTAssertGreaterThan(score, 0.5, "Conditional reasoning should score medium-high")
    }

    // MARK: - Domain Markers Tests

    func testDomainMarkers_General() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Tell me about your favorite color"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertLessThan(score, 0.3, "General query should score low")
    }

    func testDomainMarkers_Technical() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "How should I configure database sharding for scalability?"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThan(score, 0.5, "Technical domain should score high")
    }

    func testDomainMarkers_Legal() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Review this contract for legal liability issues"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThanOrEqual(score, 0.9, "Legal domain should score very high (Tier 3+ floor)")
    }

    func testDomainMarkers_Medical() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is the medical diagnosis for these symptoms?"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThanOrEqual(score, 0.9, "Medical domain should score very high (Tier 3+ floor)")
    }

    func testDomainMarkers_Financial() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Analyze this financial investment strategy for compliance"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThanOrEqual(score, 0.9, "Financial domain should score very high (Tier 3+ floor)")
    }

    func testDomainMarkers_Security() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "How should I implement authentication and encryption for this API?"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThan(score, 0.5, "Security domain should score high")
    }

    func testDomainMarkers_Business() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is our go-to-market strategy for this business model?"
        )
        let score = signals["domain_markers"] ?? 0.0

        XCTAssertGreaterThan(score, 0.4, "Business domain should score medium")
    }

    // MARK: - Memory Needs Tests

    func testMemoryNeeds_NoMemories() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Hello",
            memoryCount: 0
        )
        let score = signals["memory_needs"] ?? 0.0

        XCTAssertEqual(score, 0.0, "No memories should score 0")
    }

    func testMemoryNeeds_FewMemories() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What did we discuss?",
            memoryCount: 2
        )
        let score = signals["memory_needs"] ?? 0.0

        XCTAssertEqual(score, 0.3, "1-2 memories should score 0.3")
    }

    func testMemoryNeeds_ModerateMemories() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Tell me about the project",
            memoryCount: 4
        )
        let score = signals["memory_needs"] ?? 0.0

        XCTAssertEqual(score, 0.5, "3-4 memories should score 0.5")
    }

    func testMemoryNeeds_HighMemories() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Summarize our conversation history",
            memoryCount: 6
        )
        let score = signals["memory_needs"] ?? 0.0

        XCTAssertEqual(score, 0.7, "5-10 memories should score 0.7")
    }

    func testMemoryNeeds_VeryHighMemories() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Complete summary",
            memoryCount: 15
        )
        let score = signals["memory_needs"] ?? 0.0

        XCTAssertEqual(score, 0.9, "10+ memories should score 0.9")
    }

    // MARK: - Output Format Tests

    func testOutputFormat_ShortAnswer() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "What is HTTP? Define briefly."
        )
        let score = signals["output_format"] ?? 0.0

        XCTAssertLessThan(score, 0.4, "Short answer request should score low")
    }

    func testOutputFormat_ListRequest() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "List the main HTTP status codes"
        )
        let score = signals["output_format"] ?? 0.0

        XCTAssertGreaterThan(score, 0.4, "List request should score medium")
    }

    func testOutputFormat_StructuredDocument() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Create a detailed outline and report on this topic"
        )
        let score = signals["output_format"] ?? 0.0

        XCTAssertGreaterThan(score, 0.5, "Structured document should score high")
    }

    func testOutputFormat_ComprehensiveAnalysis() {
        let signals = ComplexityEvaluator.evaluateSignals(
            query: "Provide a comprehensive and detailed analysis of this topic"
        )
        let score = signals["output_format"] ?? 0.0

        XCTAssertGreaterThan(score, 0.7, "Comprehensive request should score very high")
    }

    // MARK: - Query Type Detection Tests

    func testDetectQueryType_Factual() {
        let type = ComplexityEvaluator.detectQueryType("What is the capital of France?")

        XCTAssertEqual(type, .factual)
    }

    func testDetectQueryType_Code() {
        let type = ComplexityEvaluator.detectQueryType("Write code to implement a function")

        XCTAssertEqual(type, .code)
    }

    func testDetectQueryType_Reasoning() {
        let type = ComplexityEvaluator.detectQueryType("Analyze why this happened")

        XCTAssertEqual(type, .reasoning)
    }

    func testDetectQueryType_Creative() {
        let type = ComplexityEvaluator.detectQueryType("Write a creative story about a dragon")

        XCTAssertEqual(type, .creative)
    }

    func testDetectQueryType_NotCreativeCode() {
        let type = ComplexityEvaluator.detectQueryType("Write code for this")

        XCTAssertEqual(type, .code, "Should detect code, not creative")
    }

    // MARK: - Ambiguous Structure Tests

    func testAmbiguousStructure_SimpleQuery() {
        let isAmbiguous = ComplexityEvaluator.hasAmbiguousStructure("What is the time?")

        XCTAssertFalse(isAmbiguous, "Simple query should not be ambiguous")
    }

    func testAmbiguousStructure_MultipleQuestions() {
        let isAmbiguous = ComplexityEvaluator.hasAmbiguousStructure(
            "What is X? How does Y work? Why is Z important?"
        )

        XCTAssertTrue(isAmbiguous, "Multiple questions should be ambiguous")
    }

    func testAmbiguousStructure_ComplexConnectors() {
        let isAmbiguous = ComplexityEvaluator.hasAmbiguousStructure(
            "This is good. However, there are issues. On the other hand, we could try this."
        )

        XCTAssertTrue(isAmbiguous, "Complex connectors should indicate ambiguity")
    }

    func testAmbiguousStructure_TwoSentencesSimple() {
        let isAmbiguous = ComplexityEvaluator.hasAmbiguousStructure(
            "This is sentence one. This is sentence two."
        )

        XCTAssertFalse(isAmbiguous, "Two simple sentences without complex connectors not ambiguous")
    }

    // MARK: - Integration Tests

    func testAllSignals_AreBetweenZeroAndOne() {
        let complexQuery = """
        Write comprehensive Python code to implement a distributed caching system
        with Redis. Analyze the trade-offs between different architecture approaches.
        Include security considerations and deployment strategy. This is for a
        financial application that requires GDPR compliance.
        """

        let signals = ComplexityEvaluator.evaluateSignals(query: complexQuery, memoryCount: 5)

        // All signals should be in valid range
        for (signal, score) in signals {
            XCTAssertGreaterThanOrEqual(score, 0.0, "\(signal) score should be >= 0")
            XCTAssertLessThanOrEqual(score, 1.0, "\(signal) score should be <= 1")
        }
    }

    func testAllSignals_ArePresent() {
        let signals = ComplexityEvaluator.evaluateSignals(query: "Test", memoryCount: 0)

        let expectedSignals = [
            "token_count",
            "code_presence",
            "reasoning_depth",
            "domain_markers",
            "memory_needs",
            "output_format"
        ]

        for expectedSignal in expectedSignals {
            XCTAssertTrue(signals.keys.contains(expectedSignal),
                         "Signal '\(expectedSignal)' should be present")
        }
    }
}
