// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "FoundationModelRouter",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "FoundationModelRouter",
            targets: ["Router", "Models", "Providers", "API", "Overlay", "Memory", "NetworkMonitoring", "Session"]
        ),
        .library(
            name: "Router",
            targets: ["Router"]
        ),
        .library(
            name: "Models",
            targets: ["Models"]
        ),
        .library(
            name: "Providers",
            targets: ["Providers"]
        ),
        .library(
            name: "API",
            targets: ["API"]
        ),
        .library(
            name: "Overlay",
            targets: ["Overlay"]
        ),
        .library(
            name: "Memory",
            targets: ["Memory"]
        ),
        .library(
            name: "NetworkMonitoring",
            targets: ["NetworkMonitoring"]
        ),
        .library(
            name: "Session",
            targets: ["Session"]
        ),
        .library(
            name: "Email",
            targets: ["Email"]
        ),
        .executable(
            name: "FoundationModelRouterApp",
            targets: ["App"]
        )
    ],
    dependencies: [
        // Phase 1: AnyLanguageModel package for unified model abstraction
        // .package(url: "https://github.com/mattt/AnyLanguageModel", branch: "main"),

        // Phase 2: Vector search and persistent storage
        // VecturaKit deferred to Phase 3 due to dependency issues
        // .package(url: "https://github.com/rryam/VecturaKit.git", exact: "1.0.0"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.11.0"),
        // SQLCipher integrated via GRDB
    ],
    targets: [
        .target(
            name: "Router",
            dependencies: ["Models"],
            path: "Sources/Router"
        ),
        .target(
            name: "Models",
            dependencies: [],
            path: "Sources/Models"
        ),
        .target(
            name: "Providers",
            dependencies: ["Models"],
            path: "Sources/Providers"
        ),
        .target(
            name: "API",
            dependencies: ["Models", "Providers"],
            path: "Sources/API"
        ),
        .target(
            name: "Overlay",
            dependencies: ["Models", "API", "Providers", "Memory"],
            path: "Sources/Overlay"
        ),
        .target(
            name: "Memory",
            dependencies: [
                "Models",
                "Providers",
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Sources/Memory"
        ),
        .target(
            name: "NetworkMonitoring",
            dependencies: ["Models"],
            path: "Sources/NetworkMonitoring",
            linkerSettings: [
                .linkedFramework("Network")
            ]
        ),
        .target(
            name: "Session",
            dependencies: ["Models", "Memory", "NetworkMonitoring"],
            path: "Sources/Session"
        ),
        .target(
            name: "Email",
            dependencies: ["Models", "Memory"],
            path: "Sources/Email"
        ),
        .executableTarget(
            name: "App",
            dependencies: ["Models", "NetworkMonitoring", "Session", "Overlay"],
            path: "Sources/App"
        ),

        // Shared test utilities (available to all test targets)
        .target(
            name: "TestUtilities",
            dependencies: [
                "Models",
                "Memory",
                "Providers",
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Tests/Shared"
        ),

        // Test targets
        .testTarget(
            name: "RouterTests",
            dependencies: ["Router", "Models", "TestUtilities"],
            path: "Tests/RouterTests"
        ),
        .testTarget(
            name: "ProvidersTests",
            dependencies: ["Providers", "Models", "API", "TestUtilities"],
            path: "Tests/ProvidersTests"
        ),
        .testTarget(
            name: "MemoryTests",
            dependencies: [
                "Memory",
                "Models",
                "TestUtilities",
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Tests/MemoryTests"
        ),
        .testTarget(
            name: "OverlayTests",
            dependencies: ["Overlay", "Providers", "Models", "TestUtilities"],
            path: "Tests/OverlayTests"
        ),
        .testTarget(
            name: "EmailTests",
            dependencies: ["Email", "Models", "Memory", "TestUtilities"],
            path: "Tests/EmailTests"
        ),
        .testTarget(
            name: "SessionTests",
            dependencies: ["Session", "Memory", "Models", "TestUtilities"],
            path: "Tests/SessionTests"
        ),
        .testTarget(
            name: "NetworkTests",
            dependencies: ["NetworkMonitoring", "Models", "TestUtilities"],
            path: "Tests/NetworkTests"
        ),
        .testTarget(
            name: "IntegrationTests",
            dependencies: [
                "Overlay",
                "Memory",
                "Email",
                "Session",
                "Router",
                "Providers",
                "Models",
                "TestUtilities"
            ],
            path: "Tests/IntegrationTests"
        ),
        .testTarget(
            name: "PerformanceTests",
            dependencies: [
                "Memory",
                "Overlay",
                "Models",
                "TestUtilities",
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Tests/PerformanceTests"
        )
    ]
)
