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
            targets: ["Router", "Models", "Providers", "API", "Overlay", "Memory"]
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
            name: "Network",
            targets: ["Network"]
        ),
        .library(
            name: "Session",
            targets: ["Session"]
        ),
        .library(
            name: "Email",
            targets: ["Email"]
        )
    ],
    dependencies: [
        // Phase 1: AnyLanguageModel package for unified model abstraction
        // .package(url: "https://github.com/mattt/AnyLanguageModel", branch: "main"),

        // Phase 2: Vector search and persistent storage
        .package(url: "https://github.com/rryam/VecturaKit.git", .exact("1.0.0")),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.0.0"),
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
            dependencies: ["Models"],
            path: "Sources/Overlay"
        ),
        .target(
            name: "Memory",
            dependencies: ["Models", "Providers", "GRDB", "VecturaKit"],
            path: "Sources/Memory"
        ),
        .target(
            name: "Network",
            dependencies: ["Models"],
            path: "Sources/Network"
        ),
        .target(
            name: "Session",
            dependencies: ["Models", "Memory", "Network"],
            path: "Sources/Session"
        ),
        .target(
            name: "Email",
            dependencies: ["Models", "Memory"],
            path: "Sources/Email"
        ),

        // Test targets
        .testTarget(
            name: "RouterTests",
            dependencies: ["Router", "Models"],
            path: "Tests/RouterTests"
        ),
        .testTarget(
            name: "ProvidersTests",
            dependencies: ["Providers", "Models", "API"],
            path: "Tests/ProvidersTests"
        ),
        .testTarget(
            name: "MemoryTests",
            dependencies: ["Memory", "Models", "GRDB"],
            path: "Tests/MemoryTests"
        ),
        .testTarget(
            name: "OverlayTests",
            dependencies: ["Overlay", "Providers"],
            path: "Tests/OverlayTests"
        ),
        .testTarget(
            name: "EmailTests",
            dependencies: ["Email", "Models"],
            path: "Tests/EmailTests"
        ),
        .testTarget(
            name: "SessionTests",
            dependencies: ["Session", "Memory"],
            path: "Tests/SessionTests"
        ),
        .testTarget(
            name: "IntegrationTests",
            dependencies: ["Overlay", "Memory", "Email", "Session", "Router", "Providers"],
            path: "Tests/IntegrationTests"
        )
    ]
)
