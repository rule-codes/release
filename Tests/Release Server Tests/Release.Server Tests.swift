#if Server
    import GitHub
    import ISO_9945
    import Synchronization
    import Testing
    @testable import Release_Server

    final class World: Sendable {
        struct State: Sendable {
            var head = World.id("e1")
            var newest = World.id("e1")
            var moving: String?
            var discarded: [Path::Path] = []
            var before: String? = World.resolved(["json": "a1"])
            var resolutions: [[Release.Server.Pin]] = [[World.pin("json", "a1")]]
            var resolved = 0
            var unbuilt: String?
            var unbuilts: [String?] = []
            var unresolveds: [String?] = []
            var fresh = false
            var untested: String?
            var tested = 0
            var built = 0
            var census: Release.Server.Answer = .init(status: nil, failure: "unreachable")
            var kept: OCI.Distribution.Reference?
            var unpushed: String?
            var unready: String?
            var readied = 0
            var unpushes: [String] = []
            var refused: String?
            var handovers: [OCI.Distribution.Reference] = []
            var starts: [Swift.Bool] = [true]
            var states: [Release.Server.Deployment.State] = [.running]
            var deployments: [Release.Server.Deployment] = [.init(id: "d0", commit: World.id("c0"), state: .running)]
            var health: [Int] = [200]
            var asked: [IETF.RFC.`3986`.URI] = []
            var record: Release.Server.Record = .recorded
            var records: [Git.Object.ID] = []
            var pruned: [Cardinal] = []
            var settled: [String] = []
            var retained: OCI.Distribution.Reference?
            var others: [Release.Server.Ticket] = []
            var given: [Cardinal] = []
            var pauses: [Swift.Duration] = []
            var log: [String] = []
            var events: [String] = []
            var environment: [Environment.Name: String] = [:]
            var summary = ["Test run with 3 tests passed"]
            var heads: [String: Git.Object.ID] = [:]
            var live: [String: Release.Server.Answer] = [:]
        }

        // SAFETY: a Mutex, not an actor: these fields change together in one step with no await inside; no atomic holds them.
        let state: Mutex<State>

        init(_ change: (inout State) -> Void = { _ in }) {
            var state = State()
            change(&state)
            self.state = Mutex(state)
        }

        static func id(_ prefix: String) -> Git.Object.ID {
            Git.Object.ID(rawValue: prefix + String(repeating: "0", count: 40 - prefix.count))!
        }

        static func short(_ prefix: String) -> String {
            let raw = id(prefix).rawValue
            return String(raw.prefix(7))
        }

        static func pin(_ identity: String, _ revision: String) -> Release.Server.Pin {
            .init(identity: .init(_unchecked: identity), revision: id(revision))
        }

        static func uri(_ text: String) -> IETF.RFC.`3986`.URI {
            do throws(IETF.RFC.`3986`.Error) { return try IETF.RFC.`3986`.URI(text) } catch { fatalError("\(error)") }
        }

        static func image(_ digest: String) -> OCI.Distribution.Reference {
            OCI.Distribution.Reference(rawValue: "ghcr.io/owner/product@sha256:" + digest + String(repeating: "0", count: 64 - digest.count))!
        }

        static func resolved(_ pins: [String: String]) -> String {
            let entries = pins.sorted { $0.key < $1.key }.map {
                #"{"identity":"\#($0.key)","kind":"remoteSourceControl","location":"https://example.com/\#($0.key)","state":{"branch":"main","revision":"\#(id($0.value))"}}"#
            }
            return #"{"originHash":"x","pins":[\#(entries.joined(separator: ","))],"version":3}"#
        }

        func read<T: Sendable>(_ body: (State) -> T) -> T { state.withLock { body($0) } }

        func note(_ event: String) {
            state.withLock { state in
                state.events.append(event)
                if event == state.moving { state.newest = World.id("e9") }
            }
        }

        var machine: Release.Server.Machine {
            .init(
                source: .init(
                    prepare: { _ in
                        self.note("prepare")
                        return self.read { .init(head: $0.head, discarded: $0.discarded) }
                    },
                    commit: { _ in
                        self.note("commit")
                        return .init(id: World.id("c1"), tree: World.id("f1"))
                    },
                    newest: { _ in self.read(\.newest) },
                    head: { input throws(Release.Server.Cause) in
                        guard let head = self.read({ $0.heads["\(input.repository)"] }) else { throw .init("fatal: repository not found") }
                        return head
                    },
                    follows: { input in input.later == input.earlier || input.later == World.id("e2") },
                    resolved: { _ in self.read(\.before) },
                    record: { input in
                        self.note("record")
                        return self.state.withLock { state in
                            state.records.append(input.commit)
                            return state.record
                        }
                    }
                ),
                builder: .init(
                    resolve: { input throws(Release.Server.Cause) in
                        self.note("resolve" + (input.only.isEmpty ? "" : " " + input.only.map(\.underlying).joined(separator: ",")))
                        let failure = self.state.withLock { state in state.unresolveds.isEmpty ? nil : state.unresolveds.removeFirst() }
                        if let failure { throw .init(failure) }
                        return self.state.withLock { state in
                            let index = Swift.min(state.resolved, state.resolutions.endIndex - 1)
                            state.resolved += 1
                            return state.resolutions[index]
                        }
                    },
                    fresh: { _ in self.read(\.fresh) },
                    build: { _ throws(Release.Server.Cause) in
                        self.note("build")
                        let failure = self.state.withLock { state in state.unbuilts.isEmpty ? state.unbuilt : state.unbuilts.removeFirst() }
                        if let failure { throw .init(failure) }
                        self.state.withLock { $0.built += 1 }
                    },
                    test: { input throws(Release.Server.Cause) in
                        self.note("test")
                        self.state.withLock { $0.environment = input.environment }
                        if let failure = self.read(\.untested) { throw .init(failure) }
                        self.state.withLock { $0.tested += 1 }
                        return self.read(\.summary)
                    }
                ),
                registry: .init(
                    ready: { _ throws(Release.Server.Cause) in
                        self.state.withLock { $0.readied += 1 }
                        if let failure = self.read(\.unready) { throw .init(failure) }
                    },
                    kept: { _ in self.read(\.kept) },
                    build: { _ in self.note("image") },
                    push: { input throws(Release.Server.Cause) in
                        self.note("push")
                        let transient = self.state.withLock { state in state.unpushes.isEmpty ? nil : state.unpushes.removeFirst() }
                        if let transient { throw .init(transient) }
                        if let failure = self.read(\.unpushed) { throw .init(failure) }
                        return World.image(input.tag.tag.map { "\($0)" } ?? "")
                    },
                    prune: { input in self.state.withLock { $0.pruned.append(input.count) } },
                    settle: { input in
                        self.state.withLock { $0.settled.append("\(input.previous.map { "\($0)" } ?? "nothing") -> \(input.image)") }
                    },
                    retained: { _ in self.read(\.retained) }
                ),
                engine: .init(
                    network: { _ in },
                    start: { input in self.note("start \(input.container.name)") },
                    execute: { _ in },
                    address: { _ in
                        do { return try IETF.RFC.`3986`.URI.Authority("127.0.0.1:49000") } catch { return nil }
                    },
                    state: { _ in .running },
                    stack: { _ in nil },
                    log: { _ in "" },
                    remove: { input in self.note("remove \(input.containers.map(\.description).joined(separator: ","))") }
                ),
                web: .init { input in
                    let address = input.question.address
                    if address.description.hasPrefix("https://rule.codes/repositories/checks.json") { return self.read(\.census) }
                    if let live = self.read({ $0.live[address.description] }) { return live }
                    return self.state.withLock { state in
                        state.asked.append(address)
                        let code = state.health.count > 1 ? state.health.removeFirst() : state.health[0]
                        return .init(status: .init(code))
                    }
                },
                host: .init(
                    ready: { _ in self.state.withLock { $0.readied += 1 } },
                    running: { _ in World.image("dd") },
                    deploy: { input throws(Release.Server.Cause) in
                        self.note("deploy")
                        if let failure = self.read(\.refused) { throw .init(failure) }
                        return self.state.withLock { state in
                            let commit = World.id("b\(state.handovers.count + 1)")
                            state.handovers.append(input.image)
                            let starts = state.starts.count > 1 ? state.starts.removeFirst() : state.starts[0]
                            if starts { state.deployments.append(.init(id: .init(_unchecked: "d\(state.handovers.count)"), commit: commit, state: .working)) }
                            return .init(commit: commit, said: starts ? "" : "push said nothing")
                        }
                    },
                    deployments: { _ in
                        self.state.withLock { state in
                            if let last = state.deployments.last, last.state == .working {
                                let next = state.states.count > 1 ? state.states.removeFirst() : state.states[0]
                                state.deployments[state.deployments.endIndex - 1] = .init(id: last.id, commit: last.commit, state: next)
                            }
                            return state.deployments
                        }
                    }
                ),
                queue: .init(
                    take: { _ in 2 },
                    others: { _ in self.read(\.others) },
                    give: { input in self.state.withLock { $0.given.append(input.ticket) } }
                ),
                pause: { duration in self.state.withLock { $0.pauses.append(duration) } },
                log: { line in self.state.withLock { $0.log.append(line) } }
            )
        }

        var logged: String { read { $0.log.joined(separator: "\n") } }
    }

    extension Release.Server {
        static var example: Release.Server {
            get throws {
                Release.Server(
                    product: "product",
                    repository: try IETF.RFC.`3986`.URI("https://github.com/owner/product.git"),
                    image: try OCI.Distribution.Reference("ghcr.io/owner/product"),
                    health: try IETF.RFC.`3986`.URI("https://product.example/health"),
                    toolchain: try .example,
                    platform: try OCI.Image.Platform("linux/amd64")
                )
            }
        }

        func with(after: [Release.Server.Dependency]) -> Release.Server {
            Release.Server(product: product, repository: repository, image: image, health: health, toolchain: toolchain, platform: platform, after: after)
        }

        func with(live: [Release.Server.Check.Request]) -> Release.Server {
            Release.Server(product: product, repository: repository, image: image, health: health, toolchain: toolchain, platform: platform, live: live)
        }

        static var probed: Release.Server {
            get throws {
                try example.with(live: [
                    .init(
                        method: .post,
                        path: ["coordination", "mcp"],
                        headers: [try IETF.RFC.`9110`.Field(name: "Authorization", value: "Bearer release-check")],
                        status: .unauthorized
                    )
                ])
            }
        }

        func with(own: [Package.Resolution.Reference.Identity]) -> Release.Server {
            Release.Server(
                product: product,
                repository: repository,
                image: image,
                health: health,
                toolchain: toolchain,
                platform: platform,
                own: own
            )
        }
    }

    extension Release.Server.Toolchain {
        static var example: Self {
            get throws {
                Self(
                    version: .init(major: 6, minor: 4, patch: 2),
                    sdk: try .init("sdk"),
                    bundle: try IETF.RFC.`3986`.URI("https://example.com/sdk.tar.gz"),
                    checksum: try #require(NIST.FIPS.`180`.`4`.Digest(hex: String(repeating: "ab", count: 32))),
                    triple: try LLVM.Triple("x86_64-swift-linux-musl")
                )
            }
        }
    }

    @Suite(.timeLimit(.minutes(1)))
    struct `Release.Server Tests` {
        let c1 = World.short("c1")

        @Test
        func `a healthy release builds once, pushes, deploys, records its pins once it answers, and keeps three images`() async throws {
            let world = World()
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome == .init(commit: World.id("c1"), image: World.image(c1), previous: World.image("dd"), pins: .recorded))
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "test", "build", "image", "push", "deploy", "record"])
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.read(\.pruned) == [Release.Server.kept])
            #expect(world.read(\.settled) == ["\(World.image("dd")) -> \(World.image(c1))"])
            #expect(world.read(\.given) == [2])
            #expect(world.read(\.asked) == [World.uri("https://product.example/health")])
        }

        @Test
        func `a rollback hands the kept previous image to the host and waits for it to run healthy`() async throws {
            let world = World { $0.retained = World.image("aa") }
            let image = try await Release.Server.example.rollback(world.machine)
            #expect(image == World.image("aa"))
            #expect(world.read(\.handovers) == [World.image("aa")])
            #expect(world.read(\.asked) == [World.uri("https://product.example/health")])
            #expect(world.read(\.pruned).isEmpty)
        }

        @Test
        func `a rollback with no kept image deploys nothing`() async throws {
            let world = World()
            await #expect(throws: Release.Server.Failure.unkept) { try await Release.Server.example.rollback(world.machine) }
            #expect(world.read(\.handovers).isEmpty)
        }

        @Test
        func `a server that names its own packages takes only their newest when every package was updated within a day`() async throws {
            let world = World { $0.fresh = true }
            _ = try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            #expect(world.read(\.events).prefix(5) == ["prepare", "resolve coordination,census", "commit", "test", "build"])
        }

        @Test
        func `a server that names its own packages updates every package once a day, and keeps the last pins when that does not build`() async throws {
            let world = World { $0.unbuilts = ["error: a lower package broke"] }
            _ = try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            #expect(world.read(\.events).prefix(7) == ["prepare", "resolve", "commit", "test", "build", "resolve coordination", "commit"])
            #expect(world.logged.contains("this route failed, so the release tries the pins of the last release with the newest coordination"))
        }

        @Test
        func `own packages whose pins do not resolve fall to updating every package`() async throws {
            let world = World {
                $0.fresh = true
                $0.unresolveds = ["error: Trait 'Time' is not declared by package 'json'"]
            }
            _ = try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            #expect(world.read(\.events).prefix(4) == ["prepare", "resolve coordination", "resolve", "commit"])
            #expect(world.logged.contains("this route did not resolve, so the release tries every package at its latest"))
        }

        @Test
        func `own packages that need a newer lower package fall to updating every package`() async throws {
            let world = World {
                $0.fresh = true
                $0.unbuilts = ["error: no member"]
            }
            _ = try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            #expect(world.read(\.events).prefix(7) == ["prepare", "resolve coordination", "commit", "test", "build", "resolve", "commit"])
        }

        @Test
        func `a handover the host starts no deployment of is made once more, and a second silence fails with what the host said, unrecorded`() async throws {
            let world = World { $0.starts = [false] }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.unstarted(commit: World.id("b2"), said: "push said nothing\n--- the second handover:\npush said nothing")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.handovers).count == 2)
            #expect(world.read(\.records).isEmpty)
            #expect(Cardinal(UInt(world.read(\.pauses).count)) == Release.Server.Waits.start + Release.Server.Waits.start)
        }

        @Test
        func `a second handover that starts a deployment releases`() async throws {
            let world = World { $0.starts = [false, true] }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.pins == .recorded)
            #expect(world.read(\.handovers).count == 2)
            #expect(world.logged.contains("the host started no deployment of \(World.short("b1"))"))
        }

        @Test
        func `a deployment the host stops fails with its id and state, and its pins are recorded, because it started`() async throws {
            let world = World { $0.states = [.working, .failed("FAIL")] }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.undeployed(deployment: "d1", state: "FAIL", image: World.image(c1), previous: World.image("dd"))) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.records) == [World.id("c1")])
        }

        @Test
        func `a running deployment whose health address never answers 200 fails with the answer, and its pins are recorded`() async throws {
            let world = World { $0.health = [503] }
            let server = try Release.Server.example
            await #expect(
                throws: Release.Server.Failure.unhealthy(
                    image: World.image(c1),
                    previous: World.image("dd"),
                    answer: "503 after \(Release.Server.Waits.health) asks"
                )
            ) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.records) == [World.id("c1")])
        }

        @Test
        func `a request after the deploy that answers as expected releases and records the pins`() async throws {
            let world = World { $0.live = ["https://product.example/coordination/mcp": .init(status: .unauthorized)] }
            let outcome = try await Release.Server.probed.run(world.machine)
            #expect(outcome.pins == .recorded)
            #expect(world.read(\.handovers) == [World.image(c1)])
            #expect(world.logged.contains("https://product.example/coordination/mcp (POST /coordination/mcp) answers 401"))
        }

        @Test
        func `a request after the deploy that answers otherwise puts back what ran before, unrecorded`() async throws {
            let world = World { $0.live = ["https://product.example/coordination/mcp": .init(status: .serviceUnavailable, body: #"{"error":"identity-unreachable"}"#)] }
            let server = try Release.Server.probed
            await #expect(
                throws: Release.Server.Failure.unanswered(
                    """
                    https://product.example/coordination/mcp (POST /coordination/mcp) answers 503, not 401, after \(Release.Server.Waits.answers) asks: {"error":"identity-unreachable"}
                    the previous release \(World.image("dd")) runs again and is healthy; main does not record the pins of \(World.image(c1))
                    """
                )
            ) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.handovers) == [World.image(c1), World.image("dd")])
            #expect(world.read(\.asked) == [World.uri("https://product.example/health"), World.uri("https://product.example/health")])
            #expect(world.read(\.records).isEmpty)
            #expect(world.read(\.settled).isEmpty)
            #expect(world.read(\.pruned).isEmpty)
        }

        @Test
        func `a put back that fails records the pins of what may still run`() async throws {
            let world = World {
                $0.live = ["https://product.example/coordination/mcp": .init(status: .serviceUnavailable)]
                $0.states = [.running, .failed("FAIL")]
            }
            let server = try Release.Server.probed
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(failure?.reason.contains("putting back \(World.image("dd")) failed, so \(World.image(c1)) may still run, and main records its pins") == true)
            #expect(world.read(\.handovers) == [World.image(c1), World.image("dd")])
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.logged.contains("putting back \(World.image("dd")), which ran before"))
        }

        @Test
        func `a health address that answers after a new instance's first 503s is waited for`() async throws {
            let world = World { $0.health = [503, 503, 200] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.asked).count == 3)
        }

        @Test
        func `the host refusing the image fails with what it said, before anything is recorded`() async throws {
            let world = World { $0.refused = "remote: unauthorized" }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.refused("remote: unauthorized")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `a failed build names each pin that moved since the last release`() async throws {
            let world = World {
                $0.resolutions = [[World.pin("json", "f42ecd5aaaa"), World.pin("http-router", "b1")]]
                $0.unbuilt = "error: no member rename"
            }
            let server = try Release.Server.example
            await #expect(
                throws: Release.Server.Failure.unbuilt(
                    "error: no member rename\nThe pins that moved since the last release:\njson: \(World.short("a1")) → f42ecd5\nhttp-router: new → \(World.short("b1"))"
                )
            ) {
                try await server.run(world.machine)
            }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `failing tests stop the release before the Linux build`() async throws {
            let world = World { $0.untested = "a test failed" }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.untested("a test failed")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
            #expect(!world.read(\.events).contains("build"))
        }

        @Test
        func `a server with a check serves PostgreSQL to its tests before the build, and removes it after a failure`() async throws {
            let world = World { $0.unbuilt = "error: no member" }
            let server = try Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                platform: Release.Server.example.platform,
                check: Release.Server.Check.example
            )
            await #expect(throws: Release.Server.Failure.self) {
                try await server.run(world.machine)
            }
            let database = "check-product-\(World.short("e1"))-database"
            let events = world.read(\.events).filter { $0.hasPrefix("start") || $0.hasPrefix("remove") || $0 == "test" || $0 == "build" }
            #expect(events.suffix(4) == ["start \(database)", "test", "build", "remove check-product-\(World.short("e1"))-server,\(database)"])
            let environment = world.read(\.environment)
            #expect(environment[try .init("POSTGRES_HOST")] == "127.0.0.1")
            #expect(environment[try .init("POSTGRES_PORT")] == "49000")
            #expect(environment[try .init("POSTGRES_PASSWORD")] == "postgres")
            #expect(environment[try .init("POSTGRES_DB")] == "test")
        }

        @Test
        func `each local change the clone discarded is named in the log`() async throws {
            let world = World { $0.discarded = ["Sources/Edited.swift"] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.logged.contains("discarded a local change in the clone: Sources/Edited.swift"))
        }

        @Test
        func `a red check in census stops the release before anything is built`() async throws {
            let world = World { $0.census = .init(status: .ok, body: #"{"checks":[{"kind":"linux","head":"\#(World.id("e1"))","state":"red","detail":"a test failed"}]}"#) }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.untested("census's linux check of \(World.short("e1")) is red; nothing was built:\na test failed")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a green check in census of a later head stands for the tests, which do not run`() async throws {
            let world = World { $0.census = .init(status: .ok, body: #"{"checks":[{"kind":"linux","head":"\#(World.id("e2"))","state":"green","run":"https://example.com/run/4"}]}"#) }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.tested) == 0)
            #expect(world.read(\.built) == 1)
        }

        @Test
        func `an image built from this tree is pushed again without a build or tests`() async throws {
            let world = World { $0.kept = OCI.Distribution.Reference(rawValue: "ghcr.io/owner/product:c0") }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == World.image("c0"))
            #expect(world.read(\.built) == 0)
            #expect(world.read(\.tested) == 0)
        }

        @Test
        func `a release that a newer ticket follows is replaced before it builds`() async throws {
            let world = World { $0.others = [.init(number: 3, process: .init(4242))] }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.replaced("the release queued after it as ticket 3, by process 4242")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.given) == [2])
            #expect(world.read(\.events).isEmpty)
        }

        @Test
        func `a release whose main has a newer head is replaced before it builds`() async throws {
            let world = World { $0.newest = World.id("e9") }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.replaced("the release of main's newer head \(World.id("e9"))")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a release whose main has a newer head before the update is replaced before it resolves`() async throws {
            let world = World { $0.newest = World.id("e9") }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine) }
            #expect(!world.read(\.events).contains("resolve"))
        }

        @Test
        func `a release whose main moves during the update is replaced before it builds`() async throws {
            let world = World { $0.moving = "resolve" }
            await #expect(throws: Release.Server.Failure.replaced("the release of main's newer head \(World.id("e9"))")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.events).contains("resolve"))
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a release whose main moves during the build is replaced before it pushes or deploys`() async throws {
            let world = World { $0.moving = "image" }
            await #expect(throws: Release.Server.Failure.replaced("the release of main's newer head \(World.id("e9"))")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.built) == 1)
            #expect(!world.read(\.events).contains("push"))
            #expect(!world.read(\.events).contains("deploy"))
        }

        @Test
        func `a dry run stops before the push, deploys and records nothing, and says so`() async throws {
            let world = World()
            let first = try Release.Server.example
            await #expect(throws: Release.Server.Failure.self) { _ = try await first.run(world.machine, stopping: true) }
            let events = world.read(\.events)
            #expect(events.contains("build"))
            #expect(!events.contains("push"))
            #expect(!events.contains("deploy"))
            #expect(!events.contains("record"))
            let server = try Release.Server.example
            do throws(Release.Server.Failure) { _ = try await server.run(World().machine, stopping: true) } catch {
                guard case .stopped = error else {
                    Issue.record("not stopped: \(error)")
                    return
                }
            }
        }

        @Test
        func `a tool that is not signed in stops the release before anything is resolved`() async throws {
            let world = World { $0.unready = "denied" }
            let server = try Release.Server.example
            do throws(Release.Server.Failure) {
                _ = try await server.run(world.machine)
                Issue.record("released")
            } catch {
                guard case .unready = error else {
                    Issue.record("not unready: \(error)")
                    return
                }
            }
            #expect(world.read(\.events) == ["prepare"])
            #expect(world.read(\.readied) == 1)
        }

        @Test
        func `a push that fails on a short outage is tried again and releases`() async throws {
            let world = World { $0.unpushes = ["timeout", "503 service unavailable"] }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == World.image(c1))
            #expect(world.read(\.events).filter { $0 == "push" }.count == 3)
            #expect(world.read(\.pauses).count >= 2)
        }

        @Test
        func `a push the registry refuses is not tried again`() async throws {
            let world = World { $0.unpushes = ["denied: requested access to the resource is denied"] }
            let server = try Release.Server.example
            do throws(Release.Server.Failure) {
                _ = try await server.run(world.machine)
                Issue.record("released")
            } catch {
                guard case .unpushed = error else {
                    Issue.record("not unpushed: \(error)")
                    return
                }
            }
            #expect(world.read(\.events).filter { $0 == "push" }.count == 1)
        }

        @Test
        func `pins that are present are not resolved again within a day of the last full update`() async throws {
            let world = World { $0.fresh = true }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == World.image(c1))
            #expect(!world.read(\.events).contains("resolve"))
            #expect(world.logged.contains("not resolved again"))
        }

        @Test
        func `the time of each phase is logged`() async throws {
            let world = World()
            _ = try await Release.Server.example.run(world.machine)
            for phase in ["the wait for other releases", "the fetch", "the sign-in check", "the update", "the build, the tests and the image", "the push", "the deployment", "the release"] {
                #expect(world.logged.contains("time: \(phase) took"))
            }
        }

        @Test
        func `a release whose main moved since the fetch deploys and says that it did not record`() async throws {
            let world = World { $0.record = .moved(World.id("e3")) }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.pins == .unrecorded)
            #expect(world.logged.contains("main moved to \(World.short("e3")) since the fetch"))
        }

        @Test
        func `the pins of a resolution are read, and those that moved are named`() {
            let before = Release.Server.Pin.pins(in: World.resolved(["json": "a1", "path": "c1"]))
            #expect(before == [World.pin("json", "a1"), World.pin("path", "c1")])
            let after = [World.pin("json", "a2"), World.pin("path", "c1")]
            #expect(Release.Server.Pin.moved(from: before, to: after) == ["json: \(World.short("a1")) → \(World.short("a2"))"])
            #expect(Release.Server.Pin.pins(in: "not json").isEmpty)
        }

        @Test
        func `census names a GitHub remote by its owner and name, and holds no other remote`() {
            #expect(Release.Server.Census.repository(of: World.uri("https://github.com/rule-works/rule-codes-host.git"))?.description == "rule-works/rule-codes-host")
            #expect(Release.Server.Census.repository(of: World.uri("https://example.com/owner/name.git")) == nil)
        }

        @Test
        func `a test that was skipped stops the release before the build, and is named`() async throws {
            let world = World {
                $0.summary = ["Test postgres() skipped: \"POSTGRES_HOST is not set\"", "Test run with 3 tests passed after 0.1 seconds"]
            }
            await #expect(throws: Release.Server.Failure.untested("tests were skipped, so this release is not tested; nothing was built:\nTest postgres() skipped: \"POSTGRES_HOST is not set\"")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a count of tests that names no skipped test does not stop the release`() {
            let summary = ["Executed 4 tests, with 0 tests skipped and 0 failures (0 unexpected) in 0.1 seconds", "Test run with 3 tests passed after 0.1 seconds"]
            #expect(Release.Server.skipped(in: summary).isEmpty)
            #expect(Release.Server.skipped(in: ["Test Case 'Store.testWrite' skipped (0.001 seconds)."]) == ["Test Case 'Store.testWrite' skipped (0.001 seconds)."])
        }

        @Test
        func `a server with a check runs its tests with its database even when census holds a green check`() async throws {
            let world = World { $0.census = .init(status: .ok, body: #"{"checks":[{"kind":"linux","head":"\#(World.id("e1"))","state":"green","run":"https://example.com/run/4"}]}"#) }
            let example = try Release.Server.example
            let server = Release.Server(
                product: example.product,
                repository: example.repository,
                image: example.image,
                health: example.health,
                toolchain: example.toolchain,
                platform: example.platform,
                check: try Release.Server.Check.example
            )
            do { _ = try await server.run(world.machine) } catch {}
            #expect(world.read(\.tested) == 1)
            #expect(world.read(\.environment)[try .init("POSTGRES_DB")] == "test")
        }

        static let reader = World.uri("https://github.com/owner/reader.git")
        static let live = World.uri("https://reader.example/version")

        @Test
        func `a dependency that runs the head of its main lets the release go on`() async throws {
            let world = World {
                $0.heads["\(Self.reader)"] = World.id("a7")
                $0.live["\(Self.live)"] = .init(status: .ok, body: #"{"commit":"\#(World.short("a7"))"}"#)
            }
            _ = try await Release.Server.example.with(after: [.init(repository: Self.reader, live: Self.live)]).run(world.machine)
            #expect(world.read(\.built) == 1)
            #expect(world.logged.contains("runs \(World.id("a7")), the head of its main"))
        }

        @Test
        func `a dependency whose pushed head is not live yet stops the release before anything resolves`() async throws {
            let world = World {
                $0.heads["\(Self.reader)"] = World.id("a8")
                $0.live["\(Self.live)"] = .init(status: .ok, body: #"{"commit":"\#(World.id("a7"))"}"#)
            }
            let server = try Release.Server.example.with(after: [.init(repository: Self.reader, live: Self.live)])
            await #expect(throws: Release.Server.Failure.premature("\(Self.reader) pushed \(World.id("a8")) to main, but \(Self.live) does not name it as the commit it runs")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `a dependency that does not answer, or whose head cannot be read, stops the release`() async throws {
            let silent = World {
                $0.heads["\(Self.reader)"] = World.id("a7")
                $0.live["\(Self.live)"] = .init(status: nil, failure: "refused")
            }
            let server = try Release.Server.example.with(after: [.init(repository: Self.reader, live: Self.live)])
            await #expect(throws: Release.Server.Failure.self) { try await server.run(silent.machine) }
            #expect(silent.read(\.events) == ["prepare"])
            let unread = World { $0.live["\(Self.live)"] = .init(status: .ok, body: World.id("a7").rawValue) }
            await #expect(throws: Release.Server.Failure.premature("the head of main of \(Self.reader) could not be read:\nfatal: repository not found")) {
                try await server.run(unread.machine)
            }
        }

        @Test
        func `a commit is found in a live answer by its full id or an abbreviation of at least seven digits`() {
            let head = World.id("a7")
            #expect(Release.Server.Dependency.runs(head, in: head.rawValue))
            #expect(Release.Server.Dependency.runs(head, in: "version " + World.short("a7")))
            #expect(!Release.Server.Dependency.runs(head, in: "a70"))
            #expect(!Release.Server.Dependency.runs(head, in: World.short("a8")))
        }
    }
#endif
