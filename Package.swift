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
        .trait(name: "Server", description: "Release Server: a server's release, over a process and a file system it is handed"),
        .trait(
            name: "Command",
            description: "Release Command: a release's command line, run from its owner's executable in one call",
            enabledTraits: ["Server"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main", traits: ["Interface"]),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/ascii", branch: "main", traits: ["Serializer"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main", traits: ["Coder"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-8259", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9110", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main", traits: ["Interface"]),
    ],
    targets: [
        .target(name: "Release"),
        .target(
            name: "Release Server",
            dependencies: [
                .target(name: "Release"),
                .product(name: "ASCII", package: "ascii"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "IETF RFC 8259", package: "ietf-rfc-8259"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "File System", package: "file-system"),
                .product(name: "File System Interface", package: "file-system"),
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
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
                .product(name: "File System Interface", package: "file-system"),
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
            ]
        ),
        .testTarget(
            name: "Release Server Tests",
            dependencies: [
                .target(name: "Release Server"),
                .product(name: "File System", package: "file-system"),
                .product(name: "File System Interface", package: "file-system"),
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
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
