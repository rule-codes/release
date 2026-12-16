#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Release_Server
    import Testing

    extension Allocations {
        // WHY: set once and never mutated; the optimizer cannot fold the counted call.
        nonisolated(unsafe) static let version = "6.4.2"

        static var toolchain: Release.Server.Toolchain {
            Release.Server.Toolchain(version: Self.version, sdk: "sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc")
        }

        static var server: Release.Server {
            Release.Server(
                product: "product",
                repository: "https://example.com/product.git",
                image: "ghcr.io/owner/product",
                health: "https://example.com/health",
                toolchain: Self.toolchain
            )
        }

        @Test
        func `Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:) by hand`() {
            Self.record("Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:)", expected: 0) {
                Benchmark.consume(Self.toolchain)
            }
        }

        @Test
        func `Release.Server.init(product:repository:image:health:toolchain:platform:folder:check:) by hand`() {
            Self.record("Release.Server.init(product:repository:image:health:toolchain:platform:folder:check:)", expected: 0) {
                Benchmark.consume(Self.server)
            }
        }

        @Test
        func `Release.Server.Check.Request.init(method:path:host:headers:body:status:) by hand`() {
            Self.record("Release.Server.Check.Request.init(method:path:host:headers:body:status:)", expected: 0) {
                Benchmark.consume(Release.Server.Check.Request(path: "/health"))
            }
        }

        @Test
        func `Release.Server.Check.Request.json(path:host:headers:body:status:) by hand`() {
            Self.record("Release.Server.Check.Request.json(path:host:headers:body:status:)", expected: 2) {
                Benchmark.consume(Release.Server.Check.Request.json(path: "/items", body: "{}"))
            }
        }

        @Test
        func `Release.Server.Check.init(database:variable:environment:port:health:requests:) by hand`() {
            Self.record("Release.Server.Check.init(database:variable:environment:port:health:requests:)", expected: 0) {
                Benchmark.consume(Release.Server.Check(database: "product", variable: "DATABASE_URL", requests: []))
            }
        }

        @Test
        func `Release.Server.Outcome.init(commit:image:previous:recorded:) by hand`() {
            Self.record("Release.Server.Outcome.init(commit:image:previous:recorded:)", expected: 0) {
                Benchmark.consume(Release.Server.Outcome(commit: "c1", image: "image", previous: nil, recorded: true))
            }
        }

    }
#endif
