#if Server
    extension Release.Server {
        public struct Toolchain: Sendable, Equatable {
            // swift-linter:disable:next raw concept
            // REASON: the release as swift.org spells it in its toolchain's folder name, such as 6.4.2; it is only ever written into that name, never compared or ordered.
            public let version: Swift.String

            public let sdk: Swift.String

            public let bundle: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the hex text `swift sdk install --checksum` takes, handed on as written; the release never computes or compares a digest.
            public let checksum: Swift.String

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

    extension Release.Server.Toolchain {
        public var image: Swift.String { "swift:\(version)" }
    }
#endif
