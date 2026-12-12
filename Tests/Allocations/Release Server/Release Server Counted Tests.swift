#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import File_System
    import File_System_Interface
    import Process
    import Process_Interface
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
                deploy: "deploy",
                health: "https://example.com/health",
                toolchain: Self.toolchain
            )
        }

        static var refusing: Release.Server.Driver {
            Release.Server.Driver(
                running: Process.Running { _ throws(Process.Error) in
                    Process.Output(status: .exited(code: 1), stdout: [], stderr: [])
                },
                reading: .system,
                pause: { _ in },
                log: { _ in },
                home: "/nonexistent-home",
                clone: "/nonexistent-clone",
                swift: "/usr/bin/swift"
            )
        }

        @Test
        func `Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:) by hand`() {
            Self.record("Release.Server.Toolchain.init(version:sdk:bundle:checksum:triple:)", expected: 0) {
                Benchmark.consume(Self.toolchain)
            }
        }

        @Test
        func `Release.Server.Toolchain.image by hand`() {
            let toolchain = Self.toolchain
            Self.record("Release.Server.Toolchain.image", expected: 1) {
                Benchmark.consume(toolchain.image)
            }
        }

        @Test
        func `Release.Server.init(product:repository:image:deploy:health:toolchain:platform:folder:check:) by hand`() {
            Self.record("Release.Server.init(product:repository:image:deploy:health:toolchain:platform:folder:check:)", expected: 0) {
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

        @Test
        func `Release.Server.Output.init(status:output:error:) by hand`() {
            Self.record("Release.Server.Output.init(status:output:error:)", expected: 0) {
                Benchmark.consume(Release.Server.Output(status: 0, output: "", error: ""))
            }
        }

        @Test
        func `Release.Server.Driver.init(running:reading:pause:log:home:clone:swift:path:) by hand`() {
            Self.record("Release.Server.Driver.init(running:reading:pause:log:home:clone:swift:path:)", expected: 0) {
                Benchmark.consume(Self.refusing)
            }
        }

        @Test
        func `Release.Server.run(_:) by hand`() {
            let server = Self.server
            let driver = Self.refusing
            Self.record("Release.Server.run(_:)", expected: 10) {
                do throws(Release.Server.Failure) {
                    Benchmark.consume(try await server.run(driver))
                } catch {
                    Benchmark.consume(error)
                }
            }
        }
    }
#endif
