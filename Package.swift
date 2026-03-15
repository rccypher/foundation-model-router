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
        )
    ],
    dependencies: [
        // AnyLanguageModel package for unified model abstraction
        // Uncomment when ready to integrate:
        // .package(url: "https://github.com/mattt/AnyLanguageModel", branch: "main")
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
            dependencies: ["Models"],
            path: "Sources/Memory"
        ),
        .testTarget(
            name: "RouterTests",
            dependencies: ["Router", "Models"],
            path: "Tests/RouterTests"
        ),
        .testTarget(
            name: "ProvidersTests",
            dependencies: ["Providers", "Models", "API"],
            path: "Tests/ProvidersTests"
        )
    ]
)
