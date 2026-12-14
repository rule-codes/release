#if Command
    import Command
    import Release_Command
    import Testing

    @Suite
    struct `Release.Server.Command Tests` {
        @Test
        func `a release takes no arguments and refuses any`() throws {
            #expect(try Release.Server.Command.parse([]) == Release.Server.Command())
            #expect(throws: Command::Command.Error.self) { try Release.Server.Command.parse(["--product", "x"]) }
        }

        @Test
        func `the help says what a release needs`() {
            #expect(Release.Server.Command.help.contains("clever logged in"))
        }

        @Test(.disabled(if: Self.windows, "the live driver spawns through /usr/bin/env: it runs on a POSIX host, where a release runs"))
        func `the live driver runs a command in a folder and captures what it writes`() {
            let driver = Release.Server.Command.driver(for: server, home: "/home")
            let output = driver.run(["pwd"], "/usr")
            #expect(output == .init(status: 0, output: "/usr\n", error: ""))
            #expect(driver.run(["false"], nil).status == 1)
            #expect(driver.clone == "/home/Library/Caches/repository")
            #expect(driver.swift == "/usr/bin/swift")
        }

        @Test
        func `a release clone is named as its repository, not as its product`() {
            #expect(Release.Server.Command.clone(of: "https://github.com/rule-codes/identity.git") == "identity")
            #expect(Release.Server.Command.clone(of: "https://github.com/rule-codes/rule-codes-host") == "rule-codes-host")
            #expect(Release.Server.Command.clone(of: "git@example.com:owner/thing.git/") == "thing")
        }

        @Test(.disabled(if: Self.windows, "the live driver spawns through /usr/bin/env: it runs on a POSIX host, where a release runs"))
        func `the live driver reads files and says whether a path exists`() {
            let driver = Release.Server.Command.driver(for: server, home: "/home")
            #expect(driver.exists("/usr/bin"))
            #expect(!driver.exists("/no/such/path"))
            #expect(driver.read("/etc/hosts") != nil)
            #expect(driver.read("/no/such/file") == nil)
        }

        @Test
        func `an unhealthy release says what stays deployed and the way back`() {
            let reason = Release.Server.Command.reason(.unhealthy(image: "image@sha256:new", previous: "image@sha256:old"))
            #expect(reason.contains("image@sha256:new stays deployed"))
            #expect(reason.hasSuffix("image@sha256:old"))
        }

        @Test
        func `a replaced release says that nothing was built and names the release that replaces it`() {
            let reason = Release.Server.Command.reason(.replaced("the release of main's newer head c9"))
            #expect(reason.contains("nothing was built"))
            #expect(reason.hasSuffix("the release of main's newer head c9"))
        }

        @Test
        func `the tests see the user and the test database of this machine, but never a password`() {
            let set = ["USER": "coen", "POSTGRES_HOST": "localhost", "POSTGRES_PASSWORD": "secret", "POSTGRES_DB": ""]
            #expect(Release.Server.Command.testing { set[$0] } == ["USER=coen", "POSTGRES_HOST=localhost"])
        }

        @Test
        func `the search path adds the standard tool directories without duplicates`() {
            let path = Release.Server.Command.path(existing: "/usr/bin:/opt/homebrew/bin", home: "/Users/example")
            let parts = path.split(separator: ":").map(Swift.String.init)
            #expect(parts == ["/usr/bin", "/opt/homebrew/bin", "/usr/local/bin", "/Users/example/.local/bin", "/bin", "/usr/sbin", "/sbin"])
        }

        @Test(.disabled(if: Self.windows, "the live driver spawns through /usr/bin/env: it runs on a POSIX host, where a release runs"))
        func `the live driver runs a command with the search path`() {
            let driver = Release.Server.Command.driver(for: server, home: "/Users/example")
            let output = driver.run(["sh", "-c", "printf %s \"$PATH\""], nil)
            #expect(output.status == 0)
            let runtimeParts = output.output.split(separator: ":").map(Swift.String.init)
            #expect(runtimeParts.contains("/usr/local/bin"))
            #expect(runtimeParts.contains("/opt/homebrew/bin"))
        }

        static var windows: Bool {
            #if os(Windows)
                true
            #else
                false
            #endif
        }

        var server: Release.Server {
            Release.Server(
                product: "product",
                repository: "https://example.com/owner/repository.git",
                image: "ghcr.io/owner/product",
                deploy: "deploy",
                health: "https://example.com/health",
                toolchain: .init(version: "0.0.0", sdk: "sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc")
            )
        }
    }
#endif
