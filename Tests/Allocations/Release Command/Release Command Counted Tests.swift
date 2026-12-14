#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Release_Command
    import Release_Server
    import Testing

    extension Allocations {
        // WHY: set once and never mutated; the optimizer cannot fold the counted call.
        nonisolated(unsafe) static let home = "/home/user"

        static var commandServer: Release.Server {
            Release.Server(
                product: "product",
                repository: "https://example.com/product.git",
                image: "ghcr.io/owner/product",
                deploy: "deploy",
                health: "https://example.com/health",
                toolchain: .init(version: "6.4.2", sdk: "sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc")
            )
        }

        @Test
        func `Release.Server.Command.init() by hand`() {
            Self.record("Release.Server.Command.init()", expected: 0) {
                Benchmark.consume(Release.Server.Command())
            }
        }

        @Test
        func `Release.Server.Command.run() by hand`() {
            var command = Release.Server.Command()
            Self.record("Release.Server.Command.run()", expected: 0) {
                do { try await command.run() } catch {}
                Benchmark.consume(command)
            }
        }

        @Test
        func `Release.Server.Command.parse(_:) by hand`() {
            let arguments: [Swift.String] = []
            Self.record("Release.Server.Command.parse(_:)", expected: 0) {
                do { Benchmark.consume(try Release.Server.Command.parse(arguments)) } catch {}
            }
        }

        @Test
        func `Release.Server.Command.help by hand`() {
            Self.record("Release.Server.Command.help", expected: 12) {
                Benchmark.consume(Release.Server.Command.help)
            }
        }

        @Test
        func `Release.Server.Command.configuration by hand`() {
            Self.record("Release.Server.Command.configuration", expected: 0) {
                Benchmark.consume(Release.Server.Command.configuration)
            }
        }

        @Test
        func `Release.Server.Command.schema by hand`() {
            Self.record("Release.Server.Command.schema", expected: 0) {
                Benchmark.consume(Release.Server.Command.schema)
            }
        }

        @Test
        func `Release.Server.Command.clone(of:) by hand`() {
            Self.record("Release.Server.Command.clone(of:)", expected: 1) {
                Benchmark.consume(Release.Server.Command.clone(of: "https://example.com/owner/product.git"))
            }
        }

        @Test
        func `Release.Server.Command.path(existing:home:) by hand`() {
            Self.record("Release.Server.Command.path(existing:home:)", expected: 11) {
                Benchmark.consume(Release.Server.Command.path(existing: "/usr/bin:/bin", home: Self.home))
            }
        }

        @Test
        func `Release.Server.Command.swift(_:home:) by hand`() {
            Self.record("Release.Server.Command.swift(_:home:)", expected: 2) {
                Benchmark.consume(Release.Server.Command.swift("6.4.2", home: Self.home))
            }
        }

        @Test
        func `Release.Server.Command.reason(_:) by hand`() {
            let failure = Release.Server.Failure.unfetched("refused")
            Self.record("Release.Server.Command.reason(_:)", expected: 2) {
                Benchmark.consume(Release.Server.Command.reason(failure))
            }
        }

        @Test
        func `Release.Server.Command.driver(for:home:) by hand`() {
            let server = Self.commandServer
            Self.record("Release.Server.Command.driver(for:home:)", expected: 31) {
                Benchmark.consume(Release.Server.Command.driver(for: server, home: Self.home))
            }
        }

        @Test
        func `Release.Server.Command.driver(for:home:clock:) by hand`() {
            let server = Self.commandServer
            Self.record("Release.Server.Command.driver(for:home:clock:)", expected: 32) {
                Benchmark.consume(Release.Server.Command.driver(for: server, home: Self.home, clock: ContinuousClock()))
            }
        }
    }
#endif
