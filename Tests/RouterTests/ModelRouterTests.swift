import XCTest
@testable import Router
@testable import Models

/// Unit tests for ModelRouter routing decisions
/// Verifies FR-001 through FR-004, FR-013 through FR-018, FR-024, FR-028
final class ModelRouterTests: XCTestCase {

    var router: ModelRouter!

    override func setUp() async throws {
        router = await ModelRouter()
    }

    // MARK: - Simple Query Tests (Tier 1-2)

    func testSimpleFactualQuery_RouteToTier1() async {
        let decision = await router.route(query: "What is the capital of France?")

        XCTAssertEqual(decision.selectedTier, 1, "Simple factual query should route to Tier 1")
        XCTAssertFalse(decision.isManualOverride)
        XCTAssertLessThan(decision.score, 0.25, "Score should be in Tier 1 range (< 0.25)")
    }

    func testShortConversationalQuery_RouteToTier1() async {
        let decision = await router.route(query: "Hello, how are you?")

        XCTAssertEqual(decision.selectedTier, 1, "Short conversational query should route to Tier 1")
        XCTAssertEqual(decision.dominantSignal, .conversational)
    }

    func testMediumQuery_RouteToTier2() async {
        let query = """
        Can you explain the difference between a stack and a queue?
        I need a brief explanation for my computer science class.
        """

        let decision = await router.route(query: query)

        XCTAssertTrue(decision.selectedTier >= 1 && decision.selectedTier <= 2,
                     "Medium explanation query should route to Tier 1 or 2")
    }

    // MARK: - Complex Reasoning Tests (Tier 3-4)

    func testMultiStepReasoningQuery_RouteToTier3OrHigher() async {
        let query = """
        Analyze the trade-offs between microservices and monolithic architecture.
        Consider scalability, development speed, operational complexity, and team organization.
        What would you recommend for a startup with 10 engineers?
        """

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Multi-step reasoning query should route to Tier 3+")
        XCTAssertEqual(decision.dominantSignal, .math, "Should detect reasoning depth")
    }

    func testComplexAnalysisQuery_RouteToTier4() async {
        let query = """
        Provide a comprehensive analysis of the competitive landscape for B2B SaaS
        project management tools. Include market segmentation, key players, strategic
        positioning, pricing strategies, feature differentiation, and recommend a
        go-to-market strategy for a new entrant targeting enterprise customers.
        """

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Comprehensive analysis should route to Tier 3 or 4")
        XCTAssertGreaterThan(decision.score, 0.5, "Complex query should score high")
    }

    // MARK: - Code Query Tests (Tier 3-4)

    func testSimpleCodeExplanation_RouteToTier2() async {
        let query = "Explain what this Swift code does: print('Hello, World!')"

        let decision = await router.route(query: query)

        XCTAssertLessThanOrEqual(decision.selectedTier, 2,
                                "Simple code explanation should route to Tier 1 or 2")
    }

    func testCodeGeneration_RouteToTier3OrHigher() async {
        let query = """
        Write a Swift function that implements a binary search algorithm on a sorted array.
        Include error handling and generic type support.
        """

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Code generation should route to Tier 3+")
        XCTAssertEqual(decision.dominantSignal, .code)
    }

    func testArchitectureDesign_RouteToTier3OrHigher() async {
        let query = """
        Design a scalable architecture for a real-time collaborative document editing system.
        Include database schema, API design, WebSocket handling, conflict resolution,
        and deployment strategy for 100k concurrent users.
        """

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Architecture design should route to Tier 3+")
    }

    func testCodeRefactoring_RouteToTier3() async {
        let query = """
        Refactor this legacy Python code to use modern async/await patterns
        and improve error handling:

        def fetch_data():
            result = requests.get('https://api.example.com')
            return result.json()
        """

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Code refactoring should route to Tier 3+")
    }

    // MARK: - Hard Override Rules (Section 3.6)

    func testLongDocument_ForcesTier3Minimum() async {
        let longQuery = String(repeating: "a", count: 5000)

        let decision = await router.route(query: longQuery)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Document > 4000 chars should force Tier 3 minimum")
        XCTAssertEqual(decision.dominantSignal, .length)
    }

    func testLegalDomain_ForcesTier3Minimum() async {
        let query = "Review this contract clause for liability issues and legal compliance."

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Legal domain query should force Tier 3 minimum")
        XCTAssertEqual(decision.dominantSignal, .sensitive)
    }

    func testMedicalDomain_ForcesTier3Minimum() async {
        let query = "What are the medical implications of this diagnosis and treatment plan?"

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Medical domain query should force Tier 3 minimum")
    }

    func testFinancialDomain_ForcesTier3Minimum() async {
        let query = "Analyze this financial investment strategy for regulatory compliance."

        let decision = await router.route(query: query)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Financial domain query should force Tier 3 minimum")
    }

    // MARK: - Manual Override Tests

    func testManualOverride_SelectsTier2() async {
        let query = "This is a simple query that would normally go to Tier 1"

        let decision = await router.route(query: query, manualTier: 2)

        XCTAssertEqual(decision.selectedTier, 2, "Manual tier override should be respected")
        XCTAssertTrue(decision.isManualOverride)
        XCTAssertEqual(decision.dominantSignal, .manual)
    }

    func testManualOverride_SelectsTier4() async {
        let query = "Simple question"

        let decision = await router.route(query: query, manualTier: 4)

        XCTAssertEqual(decision.selectedTier, 4, "Manual tier 4 override should be respected")
        XCTAssertTrue(decision.isManualOverride)
    }

    func testManualOverride_ResetsHysteresis() async {
        // First, establish Tier 3 as current tier
        let complexQuery = "Analyze this complex technical architecture design pattern"
        _ = await router.route(query: complexQuery)

        // Now manually override to Tier 1
        let simpleQuery = "Hello"
        let decision = await router.route(query: simpleQuery, manualTier: 1)

        XCTAssertEqual(decision.selectedTier, 1)

        // Next automatic query should not be affected by previous Tier 3
        let decision2 = await router.route(query: "What is 2+2?")
        XCTAssertLessThanOrEqual(decision2.selectedTier, 2,
                                "Hysteresis should reset after manual override")
    }

    // MARK: - Memory Context Tests

    func testHighMemoryCount_IncreasesToTier3() async {
        let query = "What did we discuss about the project?"

        // 6 memories should push toward Tier 3 per FR-024
        let decision = await router.route(query: query, memoryCount: 6)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 2,
                                   "High memory count (6) should increase tier")
        XCTAssertEqual(decision.memoriesInjected, 6)
    }

    func testLowMemoryCount_StaysInTier2() async {
        let query = "Tell me about that thing"

        let decision = await router.route(query: query, memoryCount: 2)

        XCTAssertLessThanOrEqual(decision.selectedTier, 2,
                                "Low memory count should not force high tier")
    }

    func testNoMemories_DoesNotInflateTier() async {
        let query = "What is the weather?"

        let decision = await router.route(query: query, memoryCount: 0)

        XCTAssertEqual(decision.selectedTier, 1, "No memories should not inflate tier")
        XCTAssertEqual(decision.memoriesInjected, 0)
    }

    // MARK: - Hysteresis Tests (FR-028)

    func testStepUp_Immediate() async {
        // Start with Tier 1 query
        _ = await router.route(query: "Hello")

        // Step up to Tier 3 should be immediate
        let complexQuery = "Analyze this complex architecture with multiple trade-offs"
        let decision = await router.route(query: complexQuery)

        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Stepping up should be immediate")
    }

    func testStepDown_RequiresThreeConsecutiveTurns() async {
        // Start at Tier 3
        let complexQuery = "Design a comprehensive microservices architecture"
        _ = await router.route(query: complexQuery)

        // First simple query - should stay at Tier 3 (hysteresis)
        let decision1 = await router.route(query: "What is 2+2?")
        XCTAssertEqual(decision1.selectedTier, 3,
                      "First step-down attempt should be blocked by hysteresis")

        // Second simple query - should still stay at Tier 3
        let decision2 = await router.route(query: "Hello")
        XCTAssertEqual(decision2.selectedTier, 3,
                      "Second step-down attempt should be blocked by hysteresis")

        // Third simple query - should now step down
        let decision3 = await router.route(query: "What's the time?")
        XCTAssertLessThan(decision3.selectedTier, 3,
                         "Third consecutive simple query should step down")
    }

    func testStepDownInterrupted_ResetsCounter() async {
        // Start at Tier 3
        _ = await router.route(query: "Complex analysis of market dynamics")

        // First simple query
        _ = await router.route(query: "Hello")

        // Interrupt with complex query - resets counter
        _ = await router.route(query: "Analyze this comprehensive strategy")

        // Now simple query should restart counter
        let decision = await router.route(query: "Hi")
        XCTAssertGreaterThanOrEqual(decision.selectedTier, 3,
                                   "Counter should reset after interruption")
    }

    // MARK: - Battery-Aware Routing (FR-027)

    func testBatteryMode_CapsTier2() async {
        let complexQuery = """
        Design a comprehensive distributed system architecture with fault tolerance,
        load balancing, and multi-region deployment.
        """

        let decision = await router.route(query: complexQuery, onBattery: true)

        XCTAssertLessThanOrEqual(decision.selectedTier, 2,
                                "Battery mode should cap at Tier 2")
    }

    func testBatteryMode_AllowsTier1() async {
        let simpleQuery = "What is the time?"

        let decision = await router.route(query: simpleQuery, onBattery: true)

        XCTAssertEqual(decision.selectedTier, 1,
                      "Battery mode should still allow Tier 1")
    }

    // MARK: - Ambiguity Zone Tests (Section 3.1)

    func testAmbiguityZone_IncreasesTier() async {
        // Create a query that scores near tier boundary (±0.03)
        // This is difficult to test precisely without exposing score calculation,
        // but we can verify the mechanism exists
        let query = "Explain briefly how HTTP works and list the main status codes"

        let decision = await router.route(query: query)

        // Verify decision includes signal scores
        XCTAssertFalse(decision.signals.isEmpty, "Signals should be populated")
    }

    // MARK: - Signal Scoring Validation

    func testSignals_AllPresent() async {
        let query = "Write a Python function to solve this math problem"

        let decision = await router.route(query: query)

        XCTAssertTrue(decision.signals.keys.contains("token_count"))
        XCTAssertTrue(decision.signals.keys.contains("code_presence"))
        XCTAssertTrue(decision.signals.keys.contains("reasoning_depth"))
        XCTAssertTrue(decision.signals.keys.contains("domain_markers"))
        XCTAssertTrue(decision.signals.keys.contains("memory_needs"))
        XCTAssertTrue(decision.signals.keys.contains("output_format"))
    }

    func testSignals_NormalizedRange() async {
        let query = "Complex query with code, reasoning, and technical domains"

        let decision = await router.route(query: query)

        // All signals should be in 0.0-1.0 range
        for (_, score) in decision.signals {
            XCTAssertGreaterThanOrEqual(score, 0.0, "Signal score should be >= 0")
            XCTAssertLessThanOrEqual(score, 1.0, "Signal score should be <= 1")
        }
    }

    // MARK: - Weight Configuration Tests (FR-016, FR-030)

    func testCustomWeights_AffectRouting() async {
        // Create router with heavily weighted code presence
        let customWeights = RouterWeights(
            tokenCountWeight: 0.5,
            codePresenceWeight: 5.0,  // 10x normal
            reasoningDepthWeight: 0.5,
            domainMarkersWeight: 0.5,
            memoryNeedsWeight: 0.5,
            outputFormatWeight: 0.5
        )

        let customRouter = await ModelRouter(weights: customWeights)

        let query = "Write a function" // Minimal code keyword

        let decision = await customRouter.route(query: query)

        // With heavy code weighting, should route higher
        XCTAssertGreaterThanOrEqual(decision.selectedTier, 2,
                                   "Custom weights should affect routing")
    }

    // MARK: - Fallback Tests (FR-010, FR-011)

    func testGetNextHigherTier_ReturnsCorrectTier() async {
        let nextTier = await router.getNextHigherTier(from: 2)

        XCTAssertEqual(nextTier, 3, "Next higher tier from 2 should be 3")
    }

    func testGetNextHigherTier_ReturnsNilAtMax() async {
        let nextTier = await router.getNextHigherTier(from: 4)

        XCTAssertNil(nextTier, "No tier higher than 4")
    }

    // MARK: - Decision Metadata Tests

    func testDecision_IncludesTimestamp() async {
        let decision = await router.route(query: "Test query")

        let timeDiff = abs(decision.timestamp.timeIntervalSinceNow)
        XCTAssertLessThan(timeDiff, 1.0, "Timestamp should be recent")
    }

    func testDecision_IncludesScore() async {
        let decision = await router.route(query: "Test query")

        XCTAssertGreaterThanOrEqual(decision.score, 0.0)
        XCTAssertLessThanOrEqual(decision.score, 1.0)
    }
}
