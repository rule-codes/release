#if Command
    import Environment
    import Process_Interface
    import Release_Clever
    import Release_Command
    import Testing
    @testable import Release_Server

    @Suite(.enabled(if: Environment.read("RELEASE_CHECK_DOCKER") != nil), .serialized)
    struct `Release.Server.Check Tests` {
        static let script = #"""
            import os, socket, struct, urllib.parse
            from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

            def database():
                url = urllib.parse.urlparse(os.environ["DATABASE_URL"])
                if urllib.parse.parse_qs(url.query) != {"sslmode": ["disable"]}:
                    return False
                connection = socket.create_connection((url.hostname, url.port), 2)
                body = b"user\0" + url.username.encode() + b"\0database\0" + url.path[1:].encode() + b"\0\0"
                connection.sendall(struct.pack("!II", len(body) + 8, 196608) + body)
                data = b""
                while True:
                    while len(data) < 5 or len(data) < struct.unpack("!I", data[1:5])[0] + 1:
                        more = connection.recv(4096)
                        if not more:
                            return False
                        data += more
                    kind, data = data[:1], data[struct.unpack("!I", data[1:5])[0] + 1:]
                    if kind == b"E":
                        return False
                    if kind == b"Z":
                        return True

            class Handler(BaseHTTPRequestHandler):
                def answer(self, status):
                    self.send_response(status)
                    self.send_header("Content-Length", "0")
                    self.end_headers()

                def do_GET(self):
                    if self.path == "/deep":
                        print("Fatal error: the stack ended", flush=True)
                        os._exit(139)
                    if self.path == "/health":
                        try:
                            ready = database()
                        except Exception:
                            ready = False
                        return self.answer(200 if ready else 503)
                    if self.path == "/environment":
                        return self.answer(200 if os.environ.get("MODE") == "check" else 500)
                    self.answer(200 if self.headers["Host"].partition(":")[0] == "served.example" else 404)

                def do_POST(self):
                    body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
                    json = self.headers.get("Content-Type") == "application/json"
                    self.answer(200 if json and b"tools/list" in body else 400)

            ThreadingHTTPServer(("0.0.0.0", int(os.environ["PORT"])), Handler).serve_forever()
            """#

        static var image: OCI.Distribution.Reference { get throws { try .init("release-check-fixture:test") } }
        let program = Process.Program(running: .spawn, path: Release.Server.Command.path(existing: Environment.read("PATH"), home: "/home"))
        var machine: Release.Server.Machine {
            get throws {
                try Release.Server.Command.machine(
                    for: Self.server,
                    on: .init(id: "app_check", name: "check"),
                    home: "/home",
                    program: program
                )
            }
        }

        static var server: Release.Server {
            get throws {
                Release.Server(
                    product: "product",
                    repository: try IETF.RFC.`3986`.URI("https://example.com/owner/repository.git"),
                    image: try .init("ghcr.io/owner/product"),
                    health: try IETF.RFC.`3986`.URI("https://example.com/health"),
                    toolchain: .init(
                        version: .init(major: 0, minor: 0, patch: 0),
                        sdk: try .init("sdk"),
                        bundle: try IETF.RFC.`3986`.URI("https://example.com/sdk.tar.gz"),
                        checksum: try #require(NIST.FIPS.`180`.`4`.Digest(hex: Swift.String(repeating: "ab", count: 32))),
                        triple: try LLVM.Triple("x86_64-swift-linux-musl")
                    ),
                    platform: try .init("linux/amd64")
                )
            }
        }

        func check(_ more: [Release.Server.Check.Request] = []) throws -> Release.Server.Check {
            Release.Server.Check(
                database: .init("product-development"),
                variable: try .init("DATABASE_URL"),
                environment: [try .init("MODE"): "check"],
                requests: [
                    .init(path: ["environment"]),
                    .init(path: [], host: .registeredName("served.example")),
                    .init(path: [], host: .registeredName("other.example"), status: 404),
                    try .json(path: ["mcp"], body: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#),
                ] + more
            )
        }

        func platform() throws -> OCI.Image.Platform {
            _ = program.run(["docker", "rm", "--force", "release-check-fixture"])
            try #require(program.run(["docker", "create", "--name", "release-check-fixture", "python:3-alpine", "python", "-c", Self.script]).succeeded)
            try #require(program.run(["docker", "commit", "release-check-fixture", "\(try Self.image)"]).succeeded)
            _ = program.run(["docker", "rm", "--force", "release-check-fixture"])
            let platform = program.run(["docker", "version", "--format", "{{.Server.Os}}/{{.Server.Arch}}"])
            try #require(platform.succeeded)
            return try OCI.Image.Platform(platform.output.prefix { !$0.isWhitespace })
        }

        func left(_ name: Swift.String) -> Swift.String {
            program.run(["docker", "ps", "--all", "--filter", "name=check-\(name)", "--format", "{{.Names}}"]).output
                + program.run(["docker", "network", "ls", "--filter", "name=check-\(name)", "--format", "{{.Name}}"]).output
        }

        // swift-linter:disable:next optimize suppression attribute
        // REASON: rule-codes/toolchain-issues#122; remove when a released toolchain compiles this test optimized.
        @_optimize(none)
        @Test(.timeLimit(.minutes(5)))
        func `a real image that answers as expected passes, and nothing of the check is left`() async throws {
            let platform = try platform()
            let migrations = try await check().run(Self.image, after: Self.image, platform: platform, name: "passes", machine)
            #expect(migrations == .unknown("the new image's database names no migration"))
            #expect(left("passes").isEmpty)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a real image that a request ends fails with that request and its last lines, and nothing is left`() async throws {
            let platform = try platform()
            let failure = await #expect(throws: Release.Server.Failure.self) {
                _ = try await check([.init(path: ["deep"]), .init(path: ["environment"])]).run(Self.image, after: nil, platform: platform, name: "ends", machine)
            }
            guard case .unchecked(let why) = failure else {
                Issue.record("\(failure as Any)")
                return
            }
            #expect(why.hasSuffix("GET /deep answers 000, not 200\nGET /environment answers 000, not 200"))
            #expect(why.contains("Fatal error: the stack ended"))
            #expect(left("ends").isEmpty)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a real image that stops at once fails without the wait, and nothing is left`() async throws {
            let platform = try platform()
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server wrote nothing")) {
                _ = try await check().run(.init("python:3-alpine"), after: nil, platform: platform, name: "stops", machine)
            }
            #expect(left("stops").isEmpty)
        }
    }
#endif
