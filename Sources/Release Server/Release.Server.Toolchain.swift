#if Server
    extension Release.Server {
        public struct Toolchain: Sendable, Equatable {
            public let version: Version.Semantic

            public let sdk: Package.SDK.ID

            public let bundle: IETF.RFC.`3986`.URI

            public let checksum: NIST.FIPS.`180`.`4`.Digest

            public let triple: LLVM.Triple

            public init(
                version: Version.Semantic,
                sdk: Package.SDK.ID,
                bundle: IETF.RFC.`3986`.URI,
                checksum: NIST.FIPS.`180`.`4`.Digest,
                triple: LLVM.Triple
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
