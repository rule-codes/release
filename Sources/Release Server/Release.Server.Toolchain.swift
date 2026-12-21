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
    extension Release.Server.Toolchain {
        public static var static644: Self {
            get throws(Release.Server.Cause) {
                guard let checksum = NIST.FIPS.`180`.`4`.Digest(hex: "3360d7f1266fa76c74dd5ab91faab000486d536b3fcebea7166e36580c398e2c") else {
                    throw Release.Server.Cause("the SDK's checksum is no SHA-256 digest")
                }
                do {
                    return Self(
                        version: .init(major: 6, minor: 4, patch: 4),
                        sdk: try .init("swift-6.4.4-RELEASE_static-linux-0.1.0"),
                        bundle: try IETF.RFC.`3986`.URI(
                            "https://download.swift.org/swift-6.4.4-release/static-sdk/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE_static-linux-0.1.0.artifactbundle.tar.gz"
                        ),
                        checksum: checksum,
                        triple: try LLVM.Triple("x86_64-swift-linux-musl")
                    )
                } catch {
                    throw Release.Server.Cause("\(error)")
                }
            }
        }
    }
#endif
