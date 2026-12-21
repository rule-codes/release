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
        .library(name: "Release Docker", targets: ["Release Docker"]),
        .library(name: "Release Clever", targets: ["Release Clever"]),
        .library(name: "Release Command", targets: ["Release Command"]),
        .library(name: "Release App", targets: ["Release App"]),
        .library(name: "Release CoreGraphics", targets: ["Release CoreGraphics"]),
    ],
    traits: [
        .trait(name: "Server", description: "Release Server: a server's release, over a process and a file system it is handed"),
        .trait(
            name: "Docker",
            description: "Release Docker: the registry and the engine answered by Docker on this machine; temporary, until rule-codes/release#7 decides its repository",
            enabledTraits: ["Server"]
        ),
        .trait(
            name: "Clever",
            description: "Release Clever: the host answered by a Clever Cloud application; temporary, until rule-codes/release#7 decides its repository",
            enabledTraits: ["Server"]
        ),
        .trait(
            name: "Command",
            description: "Release Command: a release's command line, run from its owner's executable in one call",
            enabledTraits: ["Server", "Docker", "Clever"]
        ),
        .trait(
            name: "App",
            description: "Release App: an app's release, signed with Developer ID or through the App Store, over the services it asks"
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/git", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/http", branch: "main"),
        .package(url: "https://github.com/rule-codes/http-client", branch: "main", traits: ["Socket"]),
        .package(url: "https://github.com/rule-codes/http-server", branch: "main"),
        .package(url: "https://github.com/rule-codes/linux-kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/interface", branch: "main"),
        .package(url: "https://github.com/rule-codes/ip-address", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-791", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main", traits: ["Interface"]),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/ascii", branch: "main", traits: ["Serializer"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main", traits: ["Coder"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-8259", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9110", branch: "main"),
        .package(url: "https://github.com/rule-codes/iana-media-types", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main", traits: ["Interface"]),
        .package(url: "https://github.com/rule-codes/github", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9945", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9075", branch: "main"),
        .package(url: "https://github.com/rule-codes/llvm", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180-4", branch: "main"),
        .package(url: "https://github.com/rule-codes/oci-distribution", branch: "main"),
        .package(url: "https://github.com/rule-codes/oci-image", branch: "main"),
        .package(url: "https://github.com/rule-codes/package", branch: "main"),
        .package(url: "https://github.com/rule-codes/package-manager", branch: "main"),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(url: "https://github.com/rule-codes/version", branch: "main"),
        .package(url: "https://github.com/rule-codes/licensing", branch: "main"),
        .package(url: "https://github.com/rule-codes/plist", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-8601", branch: "main"),
        .package(url: "https://github.com/rule-codes/time", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-4648", branch: "main"),
    ],
    targets: [
        .target(
            name: "Release",
            dependencies: [
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
            ]
        ),
        .target(
            name: "Release Server",
            dependencies: [
                .target(name: "Release"),
                .product(name: "ASCII", package: "ascii"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Environment", package: "environment"),
                .product(name: "NIST FIPS 180-4 Digest", package: "nist-fips-180-4"),
                .product(name: "Byte", package: "byte"),
                .product(name: "Git", package: "git"),
                .product(name: "GitHub", package: "github"),
                .product(name: "HTTP", package: "http"),
                .product(name: "HTTP Server", package: "http-server"),
                .product(name: "HTTP Server Crawl", package: "http-server"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "IETF RFC 8259", package: "ietf-rfc-8259"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
                .product(name: "IANA Media Types", package: "iana-media-types"),
                .product(name: "Interface", package: "interface"),
                .product(name: "ISO 9075", package: "iso-9075"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "LLVM Triple", package: "llvm"),
                .product(name: "OCI Distribution", package: "oci-distribution"),
                .product(name: "OCI Image", package: "oci-image"),
                .product(name: "Package", package: "package"),
                .product(name: "Package Manager", package: "package-manager"),
                .product(name: "Package Manager Model", package: "package-manager"),
                .product(name: "Path", package: "path"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
                .product(name: "Tagged", package: "tagged"),
                .product(name: "Version", package: "version"),
            ]
        ),
        .target(
            name: "Release Docker",
            dependencies: [
                .target(name: "Release Server"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986"),
                .product(name: "Linux Kernel Thread", package: "linux-kernel", condition: .when(platforms: [.linux])),
            ]
        ),
        .target(
            name: "Release Clever",
            dependencies: [
                .target(name: "Release Server"),
                .product(name: "IETF RFC 8259", package: "ietf-rfc-8259"),
                .product(name: "Kernel File", package: "kernel"),
            ]
        ),
        .target(
            name: "Release Command",
            dependencies: [
                .target(name: "Release"),
                .target(name: "Release Server"),
                .target(name: "Release Docker"),
                .target(name: "Release Clever"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "HTTP", package: "http", condition: .when(traits: ["Command"])),
                .product(name: "HTTP Client", package: "http-client", condition: .when(traits: ["Command"])),
                .product(name: "HTTP Client Network", package: "http-client", condition: .when(traits: ["Command"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Command"])),
                .product(name: "IETF RFC 791", package: "ietf-rfc-791", condition: .when(traits: ["Command"])),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110", condition: .when(traits: ["Command"])),
                .product(name: "IP Address", package: "ip-address", condition: .when(traits: ["Command"])),
                .product(name: "ISO 9945 Kernel Time", package: "iso-9945", condition: .when(traits: ["Command"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Command"])),
                .product(name: "Kernel File", package: "kernel", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "File System Interface", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Process Interface", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Time", package: "time", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Release App",
            dependencies: [
                .target(name: "Release"),
                .product(name: "NIST FIPS 180-4", package: "nist-fips-180-4", condition: .when(traits: ["App"])),
                .product(name: "NIST FIPS 180-4 Digest", package: "nist-fips-180-4", condition: .when(traits: ["App"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["App"])),
                .product(name: "File System Interface", package: "file-system", condition: .when(traits: ["App"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["App"])),
                .product(name: "IETF RFC 4648", package: "ietf-rfc-4648", condition: .when(traits: ["App"])),
                .product(name: "IETF RFC 8259", package: "ietf-rfc-8259", condition: .when(traits: ["App"])),
                .product(name: "Interface", package: "interface", condition: .when(traits: ["App"])),
                .product(name: "ISO 8601", package: "iso-8601", condition: .when(traits: ["App"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["App"])),
                .product(name: "Kernel File", package: "kernel", condition: .when(traits: ["App"])),
                .product(name: "Licensing Acknowledgements", package: "licensing", condition: .when(traits: ["App"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["App"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["App"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["App"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["App"])),
                .product(name: "Plist", package: "plist", condition: .when(traits: ["App"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["App"])),
                .product(name: "Process Interface", package: "process", condition: .when(traits: ["App"])),
                .product(name: "Time", package: "time", condition: .when(traits: ["App"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["App"])),
            ]
        ),
        .target(
            name: "Release CoreGraphics",
            dependencies: [
                .target(name: "Release App")
            ]
        ),
        .testTarget(
            name: "Release Server Tests",
            dependencies: [
                .target(name: "Release Server"),
                .product(name: "GitHub", package: "github"),
                .product(name: "ISO 9945", package: "iso-9945"),
            ]
        ),
        .testTarget(
            name: "Release Command Tests",
            dependencies: [
                .target(name: "Release Server"),
                .target(name: "Release Command"),
                .target(name: "Release Clever"),
                .product(name: "Command", package: "command"),
                .product(name: "Environment", package: "environment"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Interface", package: "process"),
                .product(name: "Git", package: "git"),
            ]
        ),
        .testTarget(
            name: "Release App Tests",
            dependencies: [
                .target(name: "Release App"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["App"])),
                .product(name: "File System Interface", package: "file-system", condition: .when(traits: ["App"])),
                .product(name: "Licensing Acknowledgements", package: "licensing", condition: .when(traits: ["App"])),
                .product(name: "Plist", package: "plist", condition: .when(traits: ["App"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["App"])),
                .product(name: "Process Interface", package: "process", condition: .when(traits: ["App"])),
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
