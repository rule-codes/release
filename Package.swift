// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "release",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Release", targets: ["Release"]),
        .library(name: "Release Server", targets: ["Release Server"]),
        .library(name: "Release Command", targets: ["Release Command"]),
    ],
    traits: [
        .trait(name: "Command", description: "Release Command: a release's command line, run from its owner's executable in one call")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main"),
    ],
    targets: [
        .target(name: "Release"),
        .target(
            name: "Release Server",
            dependencies: [
                .target(name: "Release")
            ]
        ),
        .target(
            name: "Release Command",
            dependencies: [
                .target(name: "Release"),
                .target(name: "Release Server"),
                .product(name: "Command", package: "command"),
                .product(name: "Environment", package: "environment"),
                .product(name: "File System", package: "file-system"),
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
            ]
        ),
        .testTarget(
            name: "Release Server Tests",
            dependencies: [
                .target(name: "Release Server")
            ]
        ),
        .testTarget(
            name: "Release Command Tests",
            dependencies: [
                .target(name: "Release Server"),
                .target(name: "Release Command"),
                .product(name: "Command", package: "command"),
                .product(name: "Environment", package: "environment"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
