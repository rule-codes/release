#if Server
    extension Release.Server {
        /// A Swift release and the static Linux SDK it builds with, installed by its checksum.
        public struct Toolchain: Sendable, Equatable {
            // swift-linter:disable:next raw concept
            // REASON: the release as swift.org spells it in its toolchain's folder name, such as 6.4.2; it is only ever written into that name, never compared or ordered.
            /// The Swift release, such as `6.4.2`; the machine finds its `swift` from it.
            public let version: Swift.String

            /// The SDK's name as `swift sdk list` prints it.
            public let sdk: Swift.String

            /// Where the SDK's artifact bundle is downloaded from.
            public let bundle: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the hex text `swift sdk install --checksum` takes, handed on as written; the release never computes or compares a digest.
            /// The bundle's SHA-256.
            public let checksum: Swift.String

            /// The target triple the SDK builds for.
            public let triple: Swift.String

            public init(
                // swift-linter:disable:next raw concept
                // REASON: the release as swift.org spells it in its toolchain's folder name, such as 6.4.2; it is only ever written into that name, never compared or ordered.
                version: Swift.String,
                sdk: Swift.String,
                bundle: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: the hex text `swift sdk install --checksum` takes, handed on as written; the release never computes or compares a digest.
                checksum: Swift.String,
                triple: Swift.String = "x86_64-swift-linux-musl"
            ) {
                self.version = version
                self.sdk = sdk
                self.bundle = bundle
                self.checksum = checksum
                self.triple = triple
            }
        }
    }
#endif
