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
                try Self(
                    .init(major: 6, minor: 4, patch: 4),
                    sdk: "swift-6.4.4-RELEASE_static-linux-0.1.0",
                    bundle: "https://download.swift.org/swift-6.4.4-release/static-sdk/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE_static-linux-0.1.0.artifactbundle.tar.gz",
                    checksum: .init(hex: "3360d7f1266fa76c74dd5ab91faab000486d536b3fcebea7166e36580c398e2c"),
                    triple: "x86_64-swift-linux-musl"
                )
            }
        }

        init(
            _ version: Version.Semantic,
            sdk: Swift.String,
            bundle: Swift.String,
            checksum: NIST.FIPS.`180`.Digest?,
            triple: Swift.String
        ) throws(Release.Server.Cause) {
            guard let checksum else { throw .init("the SDK's checksum is no SHA-256 digest") }
            self.init(
                version: version,
                sdk: try Release.Server.Cause.of("the SDK \(sdk)") { () throws(Package.SDK.ID.Error) in try Package.SDK.ID(sdk) },
                bundle: try Release.Server.Cause.of("the SDK's address \(bundle)") { () throws(IETF.RFC.`3986`.Error) in try IETF.RFC.`3986`.URI(bundle) },
                checksum: checksum,
                triple: try Release.Server.Cause.of("the triple \(triple)") { () throws(LLVM.Triple.Error) in try LLVM.Triple(triple) }
            )
        }
    }
#endif
