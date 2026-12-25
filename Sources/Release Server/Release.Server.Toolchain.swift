#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Toolchain: Sendable, Hashable {
            public let version: Version.Semantic

            public let sdk: Package.SDK.ID

            public let bundle: IETF.RFC.`3986`.URI

            public let checksum: NIST.FIPS.`180`.Digest

            public let triple: LLVM.Triple
        }
    }
    extension Release.Server.Toolchain {
        public static var static644: Self {
            get throws(Release.Server.Cause) {
                guard let checksum = NIST.FIPS.`180`.Digest(hex: "3360d7f1266fa76c74dd5ab91faab000486d536b3fcebea7166e36580c398e2c") else {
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
