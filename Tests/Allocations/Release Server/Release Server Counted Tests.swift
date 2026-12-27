#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Release_Server
    import Testing

    extension Allocations {
        static let version = Version.Semantic(major: 6, minor: 4, patch: 2)

        static var toolchain: Release.Server.Toolchain {
            get throws {
                Release.Server.Toolchain(
                    version: Self.version,
                    sdk: try .init("sdk"),
                    bundle: try IETF.RFC.`3986`.URI("https://example.com/sdk.tar.gz"),
                    checksum: try #require(NIST.FIPS.`180`.Digest(hex: String(repeating: "ab", count: 32))),
                    triple: try LLVM.Triple("x86_64-swift-linux-musl")
                )
            }
        }

        static var server: Release.Server {
            get throws {
                Release.Server(
                    product: "product",
                    repository: try IETF.RFC.`3986`.URI("https://example.com/product.git"),
                    image: try .init("ghcr.io/owner/product"),
                    health: try IETF.RFC.`3986`.URI("https://example.com/health"),
                    toolchain: try Self.toolchain,
                    platform: try .init("linux/amd64"),
                    database: nil
                )
            }
        }

        @Test
        func `Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:) by hand`() throws {
            let toolchain = try Self.toolchain
            Self.record("Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:)", expected: 0) {
                Benchmark.consume(Release.Server.Toolchain(version: toolchain.version, sdk: toolchain.sdk, bundle: toolchain.bundle, checksum: toolchain.checksum, triple: toolchain.triple))
            }
        }

        @Test
        func `Release.Server.init(product:repository:image:health:toolchain:platform:folder:check:) by hand`() throws {
            let server = try Self.server
            Self.record("Release.Server.init(product:repository:image:health:toolchain:platform:folder:check:)", expected: 0) {
                Benchmark.consume(
                    Release.Server(
                        product: server.product,
                        repository: server.repository,
                        image: server.image,
                        health: server.health,
                        toolchain: server.toolchain,
                        platform: server.platform,
                        database: server.database
                    )
                )
            }
        }

        @Test
        func `Release.Server.Check.Request.init(method:path:host:headers:body:status:) by hand`() {
            Self.record("Release.Server.Check.Request.init(method:path:host:headers:body:status:)", expected: 0) {
                Benchmark.consume(Release.Server.Check.Request(path: ["health"]))
            }
        }

        @Test
        func `Release.Server.Check.Request.json(path:query:host:headers:body:status:) by hand`() {
            Self.record("Release.Server.Check.Request.json(path:query:host:headers:body:status:)", expected: 2) {
                do { Benchmark.consume(try Release.Server.Check.Request.json(path: ["items"], body: "{}")) } catch {}
            }
        }

        @Test
        func `Release.Server.Check.init(database:variable:environment:port:health:requests:) by hand`() throws {
            let variable = try Environment.Name("DATABASE_URL")
            Self.record("Release.Server.Check.init(database:variable:environment:port:health:requests:)", expected: 0) {
                Benchmark.consume(Release.Server.Check(database: .init("product"), variable: variable, requests: []))
            }
        }

        @Test
        func `Release.Server.Outcome.init(commit:image:previous:pins:) by hand`() throws {
            let commit = try Git.Object.ID(String(repeating: "c1", count: 20))
            let image = try OCI.Distribution.Reference("image")
            Self.record("Release.Server.Outcome.init(commit:image:previous:pins:)", expected: 0) {
                Benchmark.consume(Release.Server.Outcome(commit: commit, image: image, previous: nil, pins: .recorded))
            }
        }

    }
#endif
