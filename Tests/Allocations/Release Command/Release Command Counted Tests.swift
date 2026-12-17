#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Release_Command
    import Release_Server
    import Testing

    extension Allocations {
        // WHY: set once and never mutated; the optimizer cannot fold the counted call.
        nonisolated(unsafe) static let home: Path = "/home/user"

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
        func `Release.Server.Command.clone(of:) by hand`() throws {
            let repository = try IETF.RFC.`3986`.URI("https://example.com/owner/product.git")
            Self.record("Release.Server.Command.clone(of:)", expected: 1) {
                Benchmark.consume(Release.Server.Command.clone(of: repository))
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
                Benchmark.consume(Release.Server.Command.swift(.init(major: 6, minor: 4, patch: 2), home: Self.home))
            }
        }

    }
#endif
