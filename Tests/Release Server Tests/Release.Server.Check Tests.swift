#if Server
    import Synchronization
    import Testing
    @testable import Release_Server

    final class Bench: Sendable {
        struct State: Sendable {
            var creations = 1
            var created = 0
            var healthy = 1
            var running = true
            var published = true
            var answers: [String: Int] = [:]
            var sitemap = ""
            var site: [String: String] = [:]
            var stack: UInt? = nil
            var started: [Release.Server.Container] = []
            var removed = 0
            var asked: [Release.Server.Question] = []
            var log: [String] = []
            var executed: [[String]] = []
            var slow: Swift.Duration = .zero
            var clock: Swift.Duration = .zero
        }

        // SAFETY: a Mutex, not an actor: these fields change together in one step with no await inside; no atomic holds them.
        let state: Mutex<State>

        init(_ change: (inout State) -> Void = { _ in }) {
            var state = State()
            change(&state)
            self.state = Mutex(state)
        }

        func read<T: Sendable>(_ body: (State) -> T) -> T { state.withLock { body($0) } }

        func machine(_ world: World) -> Release.Server.Machine {
            let base = world.machine
            return .init(
                source: base.source,
                builder: base.builder,
                registry: base.registry,
                engine: .init(
                    network: { _ in },
                    start: { input in self.state.withLock { $0.started.append(input.container) } },
                    execute: { input throws(Release.Server.Cause) in
                        try self.state.withLock { state throws(Release.Server.Cause) in
                            state.executed.append(input.arguments)
                            state.clock += state.slow
                            state.created += 1
                            if state.created < state.creations { throw .init("the database system is starting up") }
                        }
                    },
                    address: { _ in
                        guard self.read(\.published) else { return nil }
                        do { return try IETF.RFC.`3986`.URI.Authority("127.0.0.1:49000") } catch { return nil }
                    },
                    state: { _ in self.read(\.running) ? .running : .stopped },
                    stack: { _ in self.read(\.stack).map { Cardinal($0) } },
                    log: { _ in "listening on 8080" },
                    remove: { _ in self.state.withLock { $0.removed += 1 } }
                ),
                web: .init { input in
                    self.state.withLock { state in
                        let question = input.question
                        state.asked.append(question)
                        let route = "\(question.address.path ?? [])"
                        if route == "/health" {
                            state.healthy -= 1
                            return state.healthy <= 0 ? .init(status: .ok) : .init(status: nil, failure: "refused")
                        }
                        if let page = state.site[route] {
                            var type: [IETF.RFC.`9110`.Field] = []
                            var cookie: [IETF.RFC.`9110`.Field] = []
                            do {
                                type = [try IETF.RFC.`9110`.Field(name: "Content-Type", value: "text/html")]
                                cookie = [try IETF.RFC.`9110`.Field(name: "Set-Cookie", value: "session=abc; Path=/; HttpOnly")]
                            } catch {}
                            return .init(status: .ok, headers: .init(route == "/sign-in" ? cookie : type), body: page)
                        }
                        if route == "/sitemap.xml" { return .init(status: .ok, body: state.sitemap) }
                        return .init(status: .init(state.answers[route] ?? 200))
                    }
                },
                host: base.host,
                queue: base.queue,
                pause: base.pause,
                log: { line in self.state.withLock { $0.log.append(line) } },
                elapsed: { self.read(\.clock) }
            )
        }
    }

    extension Release.Server.Check {
        static var example: Release.Server.Check {
            get throws {
                Release.Server.Check(
                    database: .init("site"),
                    variable: try .init("DATABASE_URL"),
                    environment: [try .init("SECRET"): "only-for-the-check"],
                    requests: [.init(path: []), .init(path: ["missing"], status: .init(404)), .init(path: ["sign-in"], host: .registeredName("sign.example"))]
                )
            }
        }
    }

    extension Bench {
        static var image: OCI.Distribution.Reference { get throws { try .init("image:c1") } }

        static var platform: OCI.Image.Platform { get throws { try .init("linux/amd64") } }
    }

    @Suite(.timeLimit(.minutes(1)))
    struct `Release.Server.Check Tests` {
        @Test
        func `an image that answers every request as expected passes, and what the check started is removed before and after`() async throws {
            let bench = Bench { $0.answers = ["/missing": 404] }
            try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "product-c1", bench.machine(World()))
            #expect(bench.read(\.removed) == 2)
            let server = try #require(bench.read(\.started).last)
            #expect(server.environment[try .init("DATABASE_URL")] == "postgres://postgres@check-product-c1-database:5432/site?sslmode=disable")
            #expect(server.environment[try .init("PORT")] == "8080")
            #expect(server.environment[try .init("SECRET")] == "only-for-the-check")
            #expect(server.port?.value == 8080)
            let named = try #require(bench.read(\.asked).last)
            #expect(named.address == (try IETF.RFC.`3986`.URI("http://sign.example:49000/sign-in")))
            #expect(named.route == .loopback)
        }

        @Test
        func `a request with another status than expected fails, names itself and the server's last lines`() async throws {
            let bench = Bench { $0.answers = ["/missing": 200] }
            await #expect(throws: Release.Server.Failure.unchecked("GET /missing answers 200, not 404\nthe server's last lines:\nlistening on 8080")) {
                try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "product-c1", bench.machine(World()))
            }
            #expect(bench.read(\.removed) == 2)
        }

        @Test
        func `each address the sitemap names is asked`() async throws {
            let bench = Bench {
                $0.answers = ["/missing": 404, "/gone": 500]
                $0.sitemap = "<urlset><url><loc>https://product.example/gone</loc></url></urlset>"
            }
            let check = Release.Server.Check(database: .init("site"), variable: try .init("DATABASE_URL"), requests: [.init(path: ["missing"], status: .init(404))], map: ["sitemap.xml"])
            await #expect(throws: Release.Server.Failure.unchecked("GET /gone answers 500, not 200\nthe server's last lines:\nlistening on 8080")) {
                try await check.run(Bench.image, platform: Bench.platform, name: "product-c1", bench.machine(World()))
            }
        }

        @Test
        func `a database is tried for until PostgreSQL takes it, and one that never comes starts no image`() async throws {
            let late = Bench {
                $0.creations = 5
                $0.answers = ["/missing": 404]
            }
            try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "p", late.machine(World()))
            #expect(late.read(\.created) == 6)

            let never = Bench { $0.creations = 1000 }
            await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "p", never.machine(World()))
            }
            #expect(never.read(\.started).count == 1)
        }

        @Test
        func `a server that becomes healthy late is waited for, and one that stopped is not`() async throws {
            let late = Bench {
                $0.healthy = 4
                $0.answers = ["/missing": 404]
            }
            try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "p", late.machine(World()))

            let stopped = Bench {
                $0.healthy = 1000
                $0.running = false
            }
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server's last lines:\nlistening on 8080")) {
                try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "p", stopped.machine(World()))
            }
        }

        @Test
        func `a server not published on its port is reported so, unless it stopped`() async throws {
            let unpublished = Bench { $0.published = false }
            await #expect(throws: Release.Server.Failure.unchecked("the image does not answer on port 8080\nthe server's last lines:\nlistening on 8080")) {
                try await Release.Server.Check.example.run(Bench.image, platform: Bench.platform, name: "p", unpublished.machine(World()))
            }
        }

        static func site(links: Bool = true) -> [String: String] {
            [
                "/robots.txt": "User-agent: *\n", "/llms.txt": "# site\n", "/": links ? "<h1>Home</h1><a href=\"/a\">a</a><a href=\"/b\">b</a>" : "<h1>Home</h1>",
                "/a": "<h1>A</h1>", "/b": "<h1>B</h1>", "/sign-in": "",
            ]
        }

        @Test
        func `every database is made on the database server and given to the server in its own variable`() async throws {
            let bench = Bench { $0.answers = ["/missing": 404] }
            let check = Release.Server.Check(
                database: .init("site"),
                variable: try .init("DATABASE_URL"),
                requests: [],
                databases: [.init(name: .init("rule"), variable: try .init("RULE_DATABASE_URL"))]
            )
            try await check.run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            #expect(bench.read(\.created) == 3)
            let server = try #require(bench.read(\.started).last)
            #expect(server.environment[try .init("DATABASE_URL")] == "postgres://postgres@check-p-database:5432/site?sslmode=disable")
            #expect(server.environment[try .init("RULE_DATABASE_URL")] == "postgres://postgres@check-p-database:5432/rule?sslmode=disable")
        }

        @Test
        func `a crawl that reads at least the least number of pages, signed out and signed in, passes`() async throws {
            let bench = Bench { $0.site = Self.site() }
            let login = try Release.Server.Check.Request.json(path: ["sign-in"], body: "{}")
            let check = Release.Server.Check(
                database: .init("site"),
                variable: try .init("DATABASE_URL"),
                requests: [],
                crawl: .init(start: [[]], limit: 10, least: 3, login: login)
            )
            try await check.run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            let log = bench.read(\.log)
            #expect(log.contains("check: the crawl signed out read 3 pages, 3 answered 200"))
            #expect(log.contains("check: the crawl signed in read 3 pages, 3 answered 200"))
            let cookies = bench.read(\.asked).flatMap { $0.headers }.filter { $0.name == IETF.RFC.`9110`.Field.Name(unchecked: "Cookie") }
            #expect(!cookies.isEmpty && cookies.allSatisfy { $0.value.rawValue == "session=abc" })
        }

        @Test
        func `a crawl that reads fewer pages than the least number fails`() async throws {
            let bench = Bench { $0.site = Self.site(links: false) }
            let check = Release.Server.Check(database: .init("site"), variable: try .init("DATABASE_URL"), requests: [], crawl: .init(least: 3))
            await #expect(throws: Release.Server.Failure.unchecked("the crawl signed out reached 1 pages, fewer than 3\nthe server's last lines:\nlistening on 8080")) {
                try await check.run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            }
        }

        @Test
        func `a crawl stops at its limit and fails on a robots file that is missing`() async throws {
            var site = Self.site()
            site["/robots.txt"] = nil
            let bench = Bench { $0.site = site }
            let check = Release.Server.Check(database: .init("site"), variable: try .init("DATABASE_URL"), requests: [], crawl: .init(limit: 2, least: 2))
            await #expect(throws: Release.Server.Failure.unchecked("/robots.txt answers 200 with no text\nthe server's last lines:\nlistening on 8080")) {
                try await check.run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            }
            #expect(bench.read(\.log).contains("check: the crawl signed out read 2 pages, 2 answered 200"))
        }

        @Test
        func `a server whose stack use passes its budget fails, and one under it passes`() async throws {
            let check = Release.Server.Check(database: .init("site"), variable: try .init("DATABASE_URL"), requests: [], stack: 524_288)
            let over = Bench { $0.stack = 716_800 }
            await #expect(throws: Release.Server.Failure.unchecked("a thread of the server used 716800 bytes of stack, over the budget of 524288\nthe server's last lines:\nlistening on 8080")) {
                try await check.run(Bench.image, platform: Bench.platform, name: "p", over.machine(World()))
            }
            let under = Bench { $0.stack = 102_400 }
            try await check.run(Bench.image, platform: Bench.platform, name: "p", under.machine(World()))
            let unmeasured = Bench()
            try await check.run(Bench.image, platform: Bench.platform, name: "p", unmeasured.machine(World()))
            #expect(unmeasured.read(\.log).contains { $0.contains("cannot be measured here") })
        }

        @Test
        func `a check's names in Docker hold only what Docker takes`() throws {
            let names = try Release.Server.Check.Names("rule codes/host:c1")
            #expect(names.network.rawValue == "check-rule-codes-host-c1")
            #expect(names.database.rawValue == "check-rule-codes-host-c1-database")
            #expect(throws: Release.Server.Engine.Name.Error.self) { try Release.Server.Engine.Name("-check") }
        }

        @Test
        func `a JSON post keeps a content type the server gives`() throws {
            let given = try IETF.RFC.`9110`.Field(name: "Content-Type", value: "application/json-rpc")
            let request = try Release.Server.Check.Request.json(path: ["mcp"], headers: [given], body: "{}")
            #expect(request.headers == [given])
            #expect(request.method == .post)
        }

        static func writing(_ limit: Swift.Duration) throws -> Release.Server.Check {
            let example = try Release.Server.Check.example
            return Release.Server.Check(
                database: example.database,
                variable: example.variable,
                requests: [],
                write: .init(sizing: "INSERT INTO documents SELECT FROM generate_series(1, 1000000)", statement: "INSERT INTO documents DEFAULT VALUES", limit: limit)
            )
        }

        @Test
        func `a write at production size within its limit passes, after the database was brought to that size`() async throws {
            let bench = Bench { $0.slow = .milliseconds(200) }
            try await Self.writing(.seconds(1)).run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            let psql = bench.read(\.executed).filter { $0.first == "psql" }
            #expect(psql.map(\.last) == ["INSERT INTO documents SELECT FROM generate_series(1, 1000000)", "INSERT INTO documents DEFAULT VALUES"])
            #expect(psql.allSatisfy { $0.contains("site") && $0.contains("ON_ERROR_STOP=1") })
        }

        @Test
        func `a write at production size over its limit fails the check`() async throws {
            let bench = Bench { $0.slow = .seconds(24) }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Self.writing(.seconds(1)).run(Bench.image, platform: Bench.platform, name: "p", bench.machine(World()))
            }
            guard case .unchecked(let said) = failure else {
                Issue.record("not unchecked: \(String(describing: failure))")
                return
            }
            #expect(said.contains("the write at production size took 24.0 seconds, over its limit of 1.0 seconds"))
        }
    }
#endif
