#if Command
    import Environment
    import Release_Command
    import Testing
    @testable import Release_Server

    /// The check against a real image, a real PostgreSQL and a real Docker, through the live driver. It needs a
    /// running Docker that can pull `postgres:18` and `python:3-alpine`, so it runs only when asked:
    /// `RELEASE_CHECK_DOCKER=1 swift test --traits Command`.
    @Suite(.enabled(if: Environment.read("RELEASE_CHECK_DOCKER") != nil), .serialized)
    struct `Release.Server.Check Docker Tests` {
        /// A server in the image, listening on the port `PORT` gives: `/health` answers 200 only when PostgreSQL
        /// takes a connection to the database its `DATABASE_URL` names with `sslmode=disable`, `/environment` only
        /// when `MODE` reached it, `/` only under a host it serves, a post only when it is the JSON it expects, and
        /// `/deep` ends the whole server, as a page that needs more stack than a thread has does.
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
                    self.answer(200 if self.headers["Host"] == "served.example" else 404)

                def do_POST(self):
                    body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
                    json = self.headers.get("Content-Type") == "application/json"
                    self.answer(200 if json and b"tools/list" in body else 400)

            ThreadingHTTPServer(("0.0.0.0", int(os.environ["PORT"])), Handler).serve_forever()
            """#

        static let image = "release-check-fixture:test"
        let driver = Release.Server.Command.driver(for: server, home: "/home")

        static var server: Release.Server {
            Release.Server(
                product: "product",
                repository: "https://example.com/owner/repository.git",
                image: "ghcr.io/owner/product",
                deploy: "deploy",
                health: "https://example.com/health",
                toolchain: .init(version: "0.0.0", sdk: "sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc")
            )
        }

        func check(variable: Swift.String = "DATABASE_URL", _ more: [Release.Server.Check.Request] = []) -> Release.Server.Check {
            Release.Server.Check(
                database: "product-development",
                variable: variable,
                environment: ["MODE": "check"],
                requests: [
                    .init(path: "/environment"),
                    .init(path: "/", host: "served.example"),
                    .init(path: "/", host: "other.example", status: 404),
                    .json(path: "/mcp", body: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#),
                ] + more
            )
        }

        /// Docker's own platform, so the image runs without emulation, after the image is made from the script.
        func platform() throws -> Swift.String {
            _ = driver.run(["docker", "rm", "--force", "release-check-fixture"], nil)
            try #require(driver.run(["docker", "create", "--name", "release-check-fixture", "python:3-alpine", "python", "-c", Self.script], nil).status == 0)
            try #require(driver.run(["docker", "commit", "release-check-fixture", Self.image], nil).status == 0)
            _ = driver.run(["docker", "rm", "--force", "release-check-fixture"], nil)
            let platform = driver.run(["docker", "version", "--format", "{{.Server.Os}}/{{.Server.Arch}}"], nil)
            try #require(platform.status == 0)
            return Swift.String(platform.output.prefix { !$0.isWhitespace })
        }

        /// The containers and networks a check left, which must be none.
        func left(_ name: Swift.String) -> Swift.String {
            driver.run(["docker", "ps", "--all", "--filter", "name=check-\(name)", "--format", "{{.Names}}"], nil).output
                + driver.run(["docker", "network", "ls", "--filter", "name=check-\(name)", "--format", "{{.Name}}"], nil).output
        }

        @Test
        func `a real image that answers as expected passes, and nothing of the check is left`() async throws {
            let platform = try platform()
            try await check().run(Self.image, platform: platform, name: "passes", driver)
            #expect(left("passes").isEmpty)
        }

        @Test
        func `a real image that a request ends fails with that request and its last lines, and nothing is left`() async throws {
            let platform = try platform()
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await check([.init(path: "/deep"), .init(path: "/environment")]).run(Self.image, platform: platform, name: "ends", driver)
            }
            guard case .unchecked(let why) = failure else {
                Issue.record("\(failure as Any)")
                return
            }
            #expect(why.hasPrefix("GET /deep answers 000, not 200\nGET /environment answers 000, not 200\nthe server's last lines:\n"))
            #expect(why.contains("Fatal error: the stack ended"))
            #expect(left("ends").isEmpty)
        }

        @Test
        func `a real image that stops at once fails without the wait, and nothing is left`() async throws {
            let platform = try platform()
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server wrote nothing")) {
                try await check().run("python:3-alpine", platform: platform, name: "stops", driver)
            }
            #expect(left("stops").isEmpty)
        }
    }
#endif
