#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Toolchain Tests` {
        static func toolchain(
            _ sdk: String = "sdk",
            bundle: String = "https://example.com/sdk",
            triple: String = "x86_64-swift-linux-musl",
            checksum: String = String(repeating: "ab", count: 32)
        ) throws(Release.Server.Cause) -> Release.Server.Toolchain {
            try .init(.init(major: 6, minor: 4, patch: 4), sdk: sdk, bundle: bundle, checksum: .init(hex: checksum), triple: triple)
        }

        @Test
        func `a toolchain is made of texts that name one, and says which does not`() throws {
            #expect("\(try Self.toolchain().triple)" == "x86_64-swift-linux-musl")
            #expect(throws: Release.Server.Cause("the SDK's checksum is no SHA-256 digest")) { try Self.toolchain(checksum: "ab") }
            #expect(throws: Release.Server.Cause.self) { try Self.toolchain("") }
            let address = #expect(throws: Release.Server.Cause.self) { try Self.toolchain(bundle: "https://exa mple.com") }
            #expect(address?.text.hasPrefix("the SDK's address https://exa mple.com: ") == true)
            let triple = #expect(throws: Release.Server.Cause.self) { try Self.toolchain(triple: "") }
            #expect(triple?.text.hasPrefix("the triple : ") == true)
        }

        @Test
        func `a program that says nothing is explained by how it ended`() {
            #expect(Process.Output(status: .exited(code: 3)).cause.text == "exit status 3")
            #expect(Process.Output(status: .exited(code: 3), stderr: Array("no such file".utf8)).cause.text == "no such file\nexit status 3")
        }

        @Test
        func `the toolchain of Swift 6_4_4 names the SDK of its own version`() throws {
            let toolchain = try Release.Server.Toolchain.static644
            #expect(toolchain.version == .init(major: 6, minor: 4, patch: 4))
            #expect("\(toolchain.sdk)" == "swift-\(toolchain.version)-RELEASE_static-linux-0.1.0")
            #expect("\(toolchain.bundle)".hasSuffix("/\(toolchain.sdk).artifactbundle.tar.gz"))
        }
    }
#endif
