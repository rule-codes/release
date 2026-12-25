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
            var started: [Release.Server.Container] = []
            var removed = 0
            var asked: [Release.Server.Question] = []
            var log: [String] = []
            var executed: [[String]] = []
            var migrations: [String] = []
            var failing: OCI.Distribution.Reference?
            var resident: [Int] = []
            var secret: String?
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
                    start: { input throws(Release.Server.Cause) in
                        try self.state.withLock { state throws(Release.Server.Cause) in
                            state.started.append(input.container)
                            if input.container.image == state.failing { throw .init("no such image") }
                        }
                    },
                    execute: { input throws(Release.Server.Cause) in
                        try self.state.withLock { state throws(Release.Server.Cause) in
                            state.executed.append(input.arguments)
                            if input.arguments.first == "sh" { return state.resident.isEmpty ? "" : "Name:\tserver\nVmRSS:\t\(state.resident.removeFirst()) kB\nVmRSS:\t4 kB\n" }
                            if input.arguments.last?.contains("pg_stat_activity") == true { return "0\n" }
                            if input.arguments.first == "psql" { return state.migrations.isEmpty ? "" : state.migrations.removeFirst() }
                            state.created += 1
                            if state.created < state.creations { throw .init("the database system is starting up") }
                            return ""
                        }
                    },
                    run: { _ in "" },
                    address: { _ in
                        guard self.read(\.published) else { return nil }
                        do { return try IETF.RFC.`3986`.URI.Authority("127.0.0.1:49000") } catch { return nil }
                    },
                    state: { _ in self.read(\.running) ? .running : .stopped },
                    log: { _ in "listening on 8080" },
                    remove: { _ in self.state.withLock { $0.removed += 1 } }
                ),
                web: .init { input in
                    self.state.withLock { state in
                        let question = input.question
                        state.asked.append(question)
                        let route = question.address.path.isEmpty ? "/" : "\(question.address.path)"
                        if route == "/health" {
                            state.healthy -= 1
                            return state.healthy <= 0 ? .init(status: .ok) : .init(status: nil, failure: "refused")
                        }
                        if route == "/hooks/census/replay" { return .init(status: .created, body: #"{"state":"green"}"#) }
                        if route == "/sitemap.xml" { return .init(status: .ok, body: state.sitemap) }
                        return .init(status: .init(state.answers[route] ?? 200))
                    }
                },
                host: base.host,
                publisher: base.publisher,
                queue: base.queue,
                secret: { _ in self.read(\.secret) },
                pause: base.pause,
                log: { line in self.state.withLock { $0.log.append(line) } }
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
            _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "product-c1", bench.machine(World()))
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
            await #expect(throws: Release.Server.Failure.unchecked("the server's last lines:\nlistening on 8080\nGET /missing answers 200, not 404")) {
                _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "product-c1", bench.machine(World()))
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
            await #expect(throws: Release.Server.Failure.unchecked("the server's last lines:\nlistening on 8080\nGET /gone answers 500, not 200")) {
                _ = try await check.run(Bench.image, after: nil, platform: Bench.platform, name: "product-c1", bench.machine(World()))
            }
        }

        @Test
        func `a database is tried for until PostgreSQL takes it, and one that never comes starts no image`() async throws {
            let late = Bench {
                $0.creations = 5
                $0.answers = ["/missing": 404]
            }
            _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "p", late.machine(World()))
            #expect(late.read(\.created) == 5)

            let never = Bench { $0.creations = 1000 }
            await #expect(throws: Release.Server.Failure.self) {
                _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "p", never.machine(World()))
            }
            #expect(never.read(\.started).count == 1)
        }

        @Test
        func `a server that becomes healthy late is waited for, and one that stopped is not`() async throws {
            let late = Bench {
                $0.healthy = 4
                $0.answers = ["/missing": 404]
            }
            _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "p", late.machine(World()))

            let stopped = Bench {
                $0.healthy = 1000
                $0.running = false
            }
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server's last lines:\nlistening on 8080")) {
                _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "p", stopped.machine(World()))
            }
        }

        @Test
        func `a server not published on its port is reported so, unless it stopped`() async throws {
            let unpublished = Bench { $0.published = false }
            await #expect(throws: Release.Server.Failure.unchecked("the image does not answer on port 8080\nthe server's last lines:\nlistening on 8080")) {
                _ = try await Release.Server.Check.example.run(Bench.image, after: nil, platform: Bench.platform, name: "p", unpublished.machine(World()))
            }
        }

        static var replaying: Release.Server.Check {
            get throws {
                Release.Server.Check(
                    database: .init("site"),
                    variable: try .init("DATABASE_URL"),
                    requests: [.init(path: ["pages"]), .init(path: ["asks-elsewhere"])],
                    replay: .init(
                        census: try .init("https://census.example/hooks/census/replay"),
                        secret: .init(service: "census reading", account: "census"),
                        except: [.init(path: ["asks-elsewhere"])],
                        passes: 2,
                        repeats: 3
                    )
                )
            }
        }

        static var subject: Release.Server.Replay.Subject {
            get throws { .init(repository: try .init("stack/product"), commit: try #require(Git.Object.ID(rawValue: String(repeating: "c", count: 40)))) }
        }

        @Test
        func `a replay asks the load pass after pass, cuts it off, and posts the signed memory readings`() async throws {
            let bench = Bench {
                $0.resident = [100, 200, 200]
                $0.secret = "invented"
            }
            _ = try await Self.replaying.run(Bench.image, after: nil, platform: Bench.platform, name: "p", replaying: Self.subject, bench.machine(World()))
            let pages = bench.read(\.asked).filter { "\($0.address.path)" == "/pages" }
            #expect(pages.count == 8)
            #expect(pages.last?.timeout == Release.Server.Replay.cut)
            #expect(bench.read(\.asked).filter { "\($0.address.path)" == "/asks-elsewhere" }.count == 1)
            let posted = try #require(bench.read(\.asked).last)
            #expect(posted.method == .post)
            let body = try #require(posted.body)
            #expect(body.contains(#""repository":"stack/product""#))
            #expect(body.contains(#""resident":[102400,204800,204800],"running":0"#))
            #expect(posted.headers.contains { $0.value.text == Release.Server.Replay.signature(of: body, secret: "invented") })
        }

        @Test
        func `without the secret a replay posts nothing and the check still passes`() async throws {
            let bench = Bench { $0.resident = [100, 200, 200] }
            _ = try await Self.replaying.run(Bench.image, after: nil, platform: Bench.platform, name: "p", replaying: Self.subject, bench.machine(World()))
            #expect(!bench.read(\.asked).contains { $0.body != nil })
            #expect(bench.read(\.log).contains { $0.contains("holds no item of service census reading, account census") })
        }

        @Test
        func `a replay is signed as GitHub signs a webhook, which the census verifies`() {
            #expect(
                Release.Server.Replay.signature(of: "Hello, World!", secret: "It's a Secret to Everybody")
                    == "sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17"
            )
        }

        static var before: OCI.Distribution.Reference { get throws { try .init("image:b1") } }

        func migrations(_ bench: Bench) async throws -> Release.Server.Check.Migrations {
            try await Release.Server.Check.example.run(Bench.image, after: Self.before, platform: Bench.platform, name: "p", asking: false, bench.machine(World()))
        }

        @Test
        func `the image runs over the database that the image before it migrated, and the migrations it adds are named`() async throws {
            let bench = Bench { $0.migrations = ["a: 1\na: 2\n", "a: 1\na: 2\nb: 1\n"] }
            #expect(try await migrations(bench) == .added(["b: 1"]))
            #expect(bench.read(\.started).map(\.name.rawValue) == ["check-p-database", "check-p-before", "check-p-server"])
            #expect(bench.read(\.asked).count == 2)
        }

        @Test
        func `migrations are unknown when the image before does not start, or no migration is found, and never passed over`() async throws {
            let unstarted = try Self.before
            let missing = Bench {
                $0.failing = unstarted
                $0.migrations = ["a: 1\n"]
            }
            guard case .unknown(let why) = try await migrations(missing) else {
                Issue.record("the migrations are known")
                return
            }
            #expect(why.contains("did not start here"))
            #expect(try await migrations(Bench()) == .unknown("the new image's database names no migration"))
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
    }
#endif
