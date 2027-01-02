#if Server
    import ISO_9945
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing
    import Time
    @testable import Release_Server

    final class World: Sendable {
        struct State: Sendable {
            var head = World.id("e1")
            var ending: String?
            var endingAfter: Int?
            var failing: [String: String] = [:]
            var refusing: [String] = []
            var stuck = false
            var leaves = false
            var discarded: [Path::Path] = []
            var replaced: Swift.String?
            var before: String? = World.resolved(["json": "a1"])
            var resolutions: [[Release.Server.Pin]] = [[World.pin("json", "a1")]]
            var resolved = 0
            var unbuilt: String?
            var unresolvedClient: String?
            var unbuilts: [String?] = []
            var unresolveds: [String?] = []
            var untested: String?
            var untesteds: [String?] = []
            var silent = false
            var unproven: String?
            var tested: [[Environment.Name: String]] = []
            var started: [Release.Server.Container] = []
            var committed = "c1"
            var commits: [String] = []
            var pinned: [Git.Object.ID: String] = [:]
            var manifests: [Git.Object.ID: String] = [:]
            var named: [Git.Object.ID: String] = [:]
            var retained: [Release.Server.Backup.Retention] = []
            var built = 0
            var kept: OCI.Distribution.Reference?
            var images: [Git.Object.ID: OCI.Distribution.Reference] = [:]
            var unpushed: String?
            var unpushes: [String] = []
            var refused: String?
            var handovers: [OCI.Distribution.Reference] = []
            var starts: [Swift.Bool] = [true]
            var states: [Release.Server.Deployment.State] = [.running]
            var deployments: [Release.Server.Deployment] = [.init(id: "d0", commit: World.id("c0"), state: .running)]
            var health: [Int] = [200]
            var asked: [IETF.RFC.`3986`.URI] = []
            var record: Release.Server.Record = .recorded
            var recording: [Release.Server.Record] = []
            var records: [Git.Object.ID] = []
            var pruned: [Cardinal] = []
            var settled: [String] = []
            var healthy: [OCI.Distribution.Reference] = [World.image("dd")]
            var running: OCI.Distribution.Reference? = World.image("dd")
            var unlisted = 0
            var others: [Release.Server.Ticket] = []
            var given: [Cardinal] = []
            var ticket: Cardinal? = 2
            var messages: [String] = []
            var phase = Release.Server.Ticket.Phase.building
            var moves: [String] = []
            var signalled: [Bool] = []
            var migrations: [[String]] = []
            var shapes: [[String]] = []
            var clock: [Int64] = [0]
            var ran: [(arguments: [String], environment: [Environment.Name: String], reach: Release.Server.Engine.Reach)] = []
            var proofs: [Release.Server.Proof] = []
            var newest: Release.Server.Backup? = World.backup
            var pauses: [Swift.Duration] = []
            var log: [String] = []
            var events: [String] = []
            var heads: [String: Git.Object.ID] = [:]
            var live: [String: Release.Server.Answer] = [:]
            var printed: [String: String] = ["legal terms.md": "# Terms\n", "legal version": "Version of 1 May 2026\n"]
            var publications: [(texts: [Git.Path: String], subject: String)] = []
            var holding: [Git.Object.ID: [Git.Object.ID]] = [:]
            var noted: [OCI.Distribution.Reference: Git.Object.ID] = [:]
            var published: Result<Release.Server.Published, Release.Server.Cause> = .success(.committed(World.id("a1")))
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

        static let backup = Release.Server.Backup(file: "/backup/product-0.dump", made: .init(secondsSinceUnixEpoch: 0))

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
                if event == state.ending { state.phase = .stopped }
            }
        }

        func attempt(_ step: String) throws(Release.Server.Cause) {
            note(step)
            if let cause = read({ $0.failing[step] }) { throw .init(cause) }
        }

        var machine: Release.Server.Machine {
            .init(
                source: .init(
                    prepare: { _ throws(Release.Server.Cause) in
                        try self.attempt("prepare")
                        return self.read { .init(head: $0.head, discarded: $0.discarded, replaced: $0.replaced) }
                    },
                    commit: { input throws(Release.Server.Cause) in
                        try self.attempt("commit")
                        self.state.withLock { $0.messages.append(input.message) }
                        let commit = self.state.withLock { state in state.commits.isEmpty ? state.committed : state.commits.removeFirst() }
                        return .init(id: World.id(commit))
                    },
                    join: { input throws(Release.Server.Cause) in
                        try self.attempt("join \(Release.Server.abbreviated(input.commit)) to \(Release.Server.abbreviated(input.head))")
                    },
                    contains: { input in
                        input.commit == input.descendant || self.read { $0.holding[input.descendant]?.contains(input.commit) == true }
                    },
                    checkout: { input throws(Release.Server.Cause) in
                        try self.attempt("checkout \(Release.Server.abbreviated(input.commit))")
                    },
                    place: { input in
                        self.note("place \(Release.Server.abbreviated(input.commit))")
                    },
                    head: { input throws(Release.Server.Cause) in
                        guard let head = self.read({ $0.heads["\(input.repository)"] }) else { throw .init("fatal: repository not found") }
                        return head
                    },
                    resolved: { input in self.read { $0.pinned[input.commit] ?? $0.before } },
                    manifest: { input in self.read { $0.manifests[input.commit] } },
                    migrating: { input in self.read { world in world.named[input.commit].map { .init(path: "release/Migrating.txt", text: $0) } } },
                    record: { input in
                        self.note("record")
                        return self.state.withLock { state in
                            state.records.append(input.commit)
                            let answer = state.recording.isEmpty ? state.record : state.recording.removeFirst()
                            if case .moved(let newer) = answer { state.head = newer }
                            return answer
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
                    fetch: { _ throws(Release.Server.Cause) in
                        self.note("resolve client")
                        if let failure = self.read(\.unresolvedClient) { throw .init(failure) }
                    },
                    clear: { _ in },
                    build: { _ throws(Release.Server.Cause) in
                        self.note("build")
                        let failure = self.state.withLock { state in state.unbuilts.isEmpty ? state.unbuilt : state.unbuilts.removeFirst() }
                        if let failure { throw .init(failure) }
                        self.state.withLock { $0.built += 1 }
                    },
                    page: { _ throws(Release.Server.Cause) in
                        self.note("build client")
                    },
                    test: { input throws(Release.Server.Cause) in
                        self.note("test")
                        self.state.withLock { $0.tested.append(input.environment) }
                        let failure = self.state.withLock { state in state.untesteds.isEmpty ? state.untested : state.untesteds.removeFirst() }
                        if let failure { throw .init(failure) }
                    },
                    require: { input throws(Release.Server.Cause) in
                        self.note("require \(input.test.filter)")
                        self.state.withLock { $0.tested.append(input.environment) }
                        if input.test.filter == self.read(\.unproven) { throw .init("error: the page lacks the words") }
                    }
                ),
                registry: .init(
                    kept: { input in self.read { $0.kept ?? $0.images[input.commit] } },
                    build: { input throws(Release.Server.Cause) in
                        try self.attempt("image")
                        self.state.withLock { $0.images[input.commit] = input.tag }
                    },
                    push: { input throws(Release.Server.Cause) in
                        self.note("push")
                        let transient = self.state.withLock { state in state.unpushes.isEmpty ? nil : state.unpushes.removeFirst() }
                        if let transient { throw .init(transient) }
                        if let failure = self.read(\.unpushed) { throw .init(failure) }
                        return World.image(input.tag.tag.map { "\($0)" } ?? "")
                    },
                    prune: { input in self.state.withLock { $0.pruned.append(input.count) } },
                    settle: { input throws(Release.Server.Cause) in
                        if let cause = self.read({ $0.failing["settle"] }) { throw .init(cause) }
                        self.state.withLock { $0.settled.append("\(input.previous.map { "\($0)" } ?? "nothing") -> \(input.image)") }
                    },
                    healthy: { _ in self.read(\.healthy) }
                ),
                engine: .init(
                    network: { _ in },
                    start: { input throws(Release.Server.Cause) in
                        self.state.withLock { $0.started.append(input.container) }
                        try self.attempt("start \(input.container.name)")
                    },
                    execute: { _ in "" },
                    run: { input throws(Release.Server.Cause) in
                        self.state.withLock { $0.ran.append((input.arguments, input.environment, input.reach)) }
                        if input.arguments == ["--migrate"] {
                            try self.attempt("migrate")
                            return ""
                        }
                        guard let text = self.read({ $0.printed[input.arguments.joined(separator: " ")] }) else { throw .init("no such argument") }
                        return text
                    },
                    address: { _ in
                        do { return try IETF.RFC.`3986`.URI.Authority("127.0.0.1:49000") } catch { return nil }
                    },
                    state: { _ in .running },
                    log: { _ in "" },
                    remove: { input in self.note("remove \(input.containers.map(\.description).joined(separator: ","))") }
                ),
                web: .init { input in
                    let address = input.question.address
                    if let live = self.read({ $0.live[address.description] }) { return live }
                    return self.state.withLock { state in
                        state.asked.append(address)
                        if state.ending == "asked" { state.phase = .stopped }
                        let code = state.health.count > 1 ? state.health.removeFirst() : state.health[0]
                        return .init(status: .init(code))
                    }
                },
                host: .init(
                    running: { _ in self.read(\.running) },
                    deploy: { input throws(Release.Server.Cause) in
                        self.note("deploy")
                        if let failure = self.read(\.refused) { throw .init(failure) }
                        return self.state.withLock { state in
                            let commit = World.id("b\(state.handovers.count + 1)")
                            state.handovers.append(input.image)
                            let starts = state.starts.count > 1 ? state.starts.removeFirst() : state.starts[0]
                            if starts { state.deployments.append(.init(id: .init(_unchecked: "d\(state.handovers.count)"), commit: commit, state: .working)) }
                            return .init(commit: commit, said: starts || state.silent ? "" : "push said nothing")
                        }
                    },
                    deployments: { _ throws(Release.Server.Cause) in
                        let unlisted = self.state.withLock { state in
                            state.unlisted -= 1
                            return state.unlisted >= 0
                        }
                        if unlisted { throw .init("not logged in") }
                        return self.state.withLock { state in
                            if let last = state.deployments.last, last.state == .working {
                                let next = state.states.count > 1 ? state.states.removeFirst() : state.states[0]
                                state.deployments[state.deployments.endIndex - 1] = .init(id: last.id, commit: last.commit, state: next)
                            }
                            return state.deployments
                        }
                    },
                    address: { _ throws(Release.Server.Cause) in
                        try self.attempt("address")
                        return try .init("postgres://someone:s%40fe@live.example:6000/data")
                    },
                    database: { _ throws(Release.Server.Cause) in throw .init("a release asks the application for its database") }
                ),
                publisher: .init { input throws(Release.Server.Cause) in
                    self.note("publish")
                    self.state.withLock { $0.publications.append((input.texts, input.subject)) }
                    return try self.read(\.published).get()
                },
                queue: .init(
                    take: { _ in self.read(\.ticket) },
                    others: { _ in self.read(\.others) },
                    move: { input in
                        self.state.withLock { state in
                            state.moves.append("\(input.ticket) \(input.phase) \(input.next)")
                            if let index = state.refusing.firstIndex(of: "\(input.ticket) \(input.phase) \(input.next)") {
                                state.refusing.remove(at: index)
                                return false
                            }
                            if input.ticket == 2 {
                                guard state.phase == input.phase else { return false }
                                state.phase = input.next
                                return true
                            }
                            guard let index = state.others.firstIndex(where: { $0.number == input.ticket && $0.phase == input.phase }) else { return false }
                            state.others[index] = .init(number: input.ticket, process: state.others[index].process, phase: input.next)
                            return true
                        }
                    },
                    end: { input in
                        self.state.withLock { state in
                            state.signalled.append(input.whole)
                            if !state.stuck { state.others.removeAll { $0.number == input.ticket.number } }
                        }
                    },
                    stopped: { _ in self.read { $0.phase == .stopped } },
                    give: { input in self.state.withLock { $0.given.append(input.ticket) } }
                ),
                ledger: .init(
                    commit: { input in self.read { $0.noted[input.image] } },
                    keep: { input throws(Release.Server.Cause) in
                        if let cause = self.read({ $0.failing["keep"] }) { throw .init(cause) }
                        self.state.withLock { $0.noted[input.image] = input.commit }
                    }
                ),
                vault: .init(
                    dump: { input throws(Release.Server.Cause) in
                        try self.attempt("dump \(input.schemas.map(\.name).joined(separator: ","))")
                        return World.backup
                    },
                    newest: { _ throws(Release.Server.Cause) in
                        if let cause = self.read({ $0.failing["newest"] }) { throw .init(cause) }
                        return self.read(\.newest)
                    },
                    restore: { _ throws(Release.Server.Cause) in
                        try self.attempt("restore")
                        return .init(name: .init("scratch"), address: World.uri("postgres://swift@host.docker.internal:5432/scratch"))
                    },
                    migrations: { _ in
                        self.state.withLock { state in state.migrations.isEmpty ? [] : state.migrations.removeFirst().map { .init($0) } }
                    },
                    objects: { _ in self.state.withLock { state in state.shapes.isEmpty ? [] : state.shapes.removeFirst() } },
                    drop: { _ throws(Release.Server.Cause) in try self.attempt("drop") },
                    record: { input throws(Release.Server.Cause) in
                        try self.attempt("proof")
                        self.state.withLock { $0.proofs.append(input.proof) }
                    },
                    hold: { _ throws(Release.Server.Cause) in try self.attempt("hold") },
                    retained: { _ in self.read(\.retained) }
                ),
                now: {
                    self.state.withLock { state in
                        .init(secondsSinceUnixEpoch: state.clock.count > 1 ? state.clock.removeFirst() : state.clock[0])
                    }
                },
                pause: { duration in
                    self.state.withLock { state in
                        state.pauses.append(duration)
                        if state.leaves { state.others = [] }
                        if state.ending == "pause" || state.pauses.count == state.endingAfter { state.phase = .stopped }
                    }
                },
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
                    platform: try OCI.Image.Platform("linux/amd64"),
                    database: nil
                )
            }
        }

        static var paged: Release.Server {
            get throws {
                let example = try example
                return Release.Server(
                    product: example.product,
                    repository: example.repository,
                    image: example.image,
                    health: example.health,
                    toolchain: example.toolchain,
                    platform: example.platform,
                    database: example.database,
                    page: .init(folder: "../product-web", product: "product-web")
                )
            }
        }

        func with(check: Release.Server.Check) -> Release.Server {
            Release.Server(
                product: product,
                repository: repository,
                image: image,
                health: health,
                toolchain: toolchain,
                platform: platform,
                database: database,
                check: check,
                own: ["coordination"]
            )
        }

        func with(after: [Release.Server.Dependency]) -> Release.Server {
            Release.Server(product: product, repository: repository, image: image, health: health, toolchain: toolchain, platform: platform, database: database, after: after)
        }

        func with(live: [Release.Server.Check.Request]) -> Release.Server {
            Release.Server(product: product, repository: repository, image: image, health: health, toolchain: toolchain, platform: platform, database: database, live: live)
        }

        static var published: Release.Server {
            get throws {
                let example = try example
                return Release.Server(
                    product: example.product,
                    repository: example.repository,
                    image: example.image,
                    health: example.health,
                    toolchain: example.toolchain,
                    platform: example.platform,
                    database: example.database,
                    publication: .init(
                        repository: try IETF.RFC.`3986`.URI("https://github.com/owner/texts"),
                        files: [.init(path: "terms.md", arguments: ["legal", "terms.md"])],
                        subject: ["legal", "version"],
                        token: .init(service: "texts-release", account: "texts")
                    )
                )
            }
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
                database: database,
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
                    checksum: try #require(NIST.FIPS.`180`.Digest(hex: String(repeating: "ab", count: 32))),
                    triple: try LLVM.Triple("x86_64-swift-linux-musl")
                )
            }
        }
    }

    @Suite(.hang)
    struct `Release.Server Tests` {
        let c1 = World.short("c1")

        @Test
        func `a healthy release builds once, pushes, deploys, records its pins once it answers, and keeps three images`() async throws {
            let world = World()
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome == .init(commit: World.id("c1"), image: World.image(c1), previous: World.image("dd"), pins: .recorded))
            #expect(world.read(\.events) == ["prepare", "commit", "build", "image", "push", "deploy", "record"])
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.read(\.pruned) == [Release.Server.kept])
            #expect(world.read(\.settled) == ["\(World.image("dd")) -> \(World.image(c1))"])
            #expect(world.read(\.given) == [2])
            #expect(world.read(\.asked) == [World.uri("https://product.example/health")])
        }

        @Test
        func `a healthy release publishes what the released image prints, and one that names nothing publishes nothing`() async throws {
            let world = World()
            _ = try await Release.Server.published.run(world.machine)
            #expect(world.read(\.events).suffix(3) == ["deploy", "record", "publish"])
            #expect(world.read { $0.publications.map(\.texts) } == [["terms.md": "# Terms\n"]])
            #expect(world.read { $0.publications.map(\.subject) } == ["Version of 1 May 2026"])
            #expect(world.logged.contains("published 1 files to https://github.com/owner/texts as a100000: Version of 1 May 2026"))
            let silent = World()
            _ = try await Release.Server.example.run(silent.machine)
            #expect(silent.read { $0.publications.isEmpty })
        }

        @Test
        func `a publication that fails is logged and the release stands`() async throws {
            let worlds = [
                World { $0.published = .failure(.init("the push was refused")) },
                World { $0.printed["legal terms.md"] = nil },
                World { $0.printed["legal terms.md"] = "\n" },
            ]
            for world in worlds {
                let outcome = try await Release.Server.published.run(world.machine)
                #expect(outcome.pins == .recorded)
                #expect(world.logged.contains("the files were not published to https://github.com/owner/texts; the release stands:"))
                #expect(world.read(\.handovers) == [World.image(c1)])
            }
        }

        @Test
        func `a publication whose subject is two lines publishes nothing, and one that changes nothing says so`() async throws {
            let world = World { $0.printed["legal version"] = "one\ntwo\n" }
            _ = try await Release.Server.published.run(world.machine)
            #expect(world.logged.hasSuffix("the release stands:\nthe subject is more than one line:\none\ntwo"))
            #expect(world.read { $0.publications.isEmpty })
            let same = World { $0.published = .success(.unchanged) }
            _ = try await Release.Server.published.run(same.machine)
            #expect(same.logged.hasSuffix("https://github.com/owner/texts holds these files already; its token still works"))
        }

        @Test
        func `a missing token is one line, and the release goes on`() async throws {
            let world = World { $0.published = .success(.tokenless) }
            let outcome = try await Release.Server.published.run(world.machine)
            #expect(outcome.pins == .recorded)
            #expect(world.read(\.log).last == "nothing was published to https://github.com/owner/texts: the login keychain holds no item of service texts-release, account texts")
        }

        @Test
        func `a release that is not healthy publishes nothing`() async throws {
            let world = World { $0.health = Array(repeating: 503, count: 20) + [200] }
            let server = try Release.Server.published
            await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(world.read { $0.publications.isEmpty })
        }

        @Test
        func `a deployment the host stops fails with its id and state, and records nothing, because what ran before still runs`() async throws {
            let world = World { $0.states = [.working, .failed("FAIL")] }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.undeployed(deployment: "d1", state: "FAIL", image: World.image(c1), previous: World.image("dd"))) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.records).isEmpty)
        }

        @Test(arguments: [Release.Server.Mode.normal, .founder(newest: [])])
        func `a deployed server that is not healthy makes way for the image before it, unrecorded, in each mode`(_ mode: Release.Server.Mode) async throws {
            let world = World { $0.health = Array(repeating: 503, count: 20) + [200] }
            let server = try Release.Server.example
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine, mode) }
            #expect(failure?.reason.contains("answers 503, not 200, after \(Release.Server.Waits.health) asks") == true)
            #expect(failure?.reason.contains("the image before, \(World.image("dd")), runs again and answers") == true)
            #expect(world.read(\.handovers) == [World.image(c1), World.image("dd")])
            #expect(world.read(\.records).isEmpty)
            #expect(world.read(\.settled).isEmpty)
            #expect(world.read(\.pruned).isEmpty)
        }

        @Test
        func `a request after the deploy that answers otherwise puts back what ran before`() async throws {
            let world = World { $0.live = ["https://product.example/coordination/mcp": .init(status: .serviceUnavailable, body: "identity-unreachable")] }
            let server = try Release.Server.probed
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(failure?.reason.contains("answers 503, not 401, after \(Release.Server.Waits.answers) asks: identity-unreachable") == true)
            #expect(world.read(\.handovers) == [World.image(c1), World.image("dd")])
        }

        @Test
        func `a put back that fails records the pins of what may still run`() async throws {
            let world = World {
                $0.health = [503]
                $0.states = [.running, .failed("FAIL")]
            }
            let server = try Release.Server.example
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(failure?.reason.contains("putting back \(World.image("dd")) failed, so \(World.image(c1)) may still run, and main records its pins") == true)
            #expect(world.read(\.records) == [World.id("c1")])
        }

        @Test
        func `founder mode builds main's head on its own pins, and checks no image and says so`() async throws {
            let world = World()
            let server = try Release.Server.example.with(check: .example)
            _ = try await server.run(world.machine, .founder(newest: []))
            let events = world.read(\.events).filter { !$0.hasPrefix("start") && !$0.hasPrefix("remove") }
            #expect(events == ["prepare", "commit", "build", "image", "push", "deploy", "record"])
            #expect(world.logged.contains("founder mode, which only Coen orders. Skipped: "))

            let broken = World { $0.unbuilt = "error: no member" }
            await #expect(throws: Release.Server.Failure.unbuilt("error: no member")) { try await server.run(broken.machine, .founder(newest: [])) }
            #expect(broken.read(\.events) == ["prepare", "commit", "build"])
        }

        @Test
        func `founder mode moves only the packages it is given`() async throws {
            let world = World()
            _ = try await Release.Server.example.run(world.machine, .founder(newest: ["identity"]))
            #expect(world.read(\.events).prefix(3) == ["prepare", "resolve identity", "commit"])
        }

        @Test
        func `founder mode ends an older release that builds, and waits for one that deploys`() async throws {
            let building = World { $0.others = [.init(number: 1, process: .init(4242))] }
            _ = try await Release.Server.example.run(building.machine, .founder(newest: []))
            #expect(building.read(\.moves).first == "1 building stopped")
            #expect(building.read(\.signalled) == [false])

            let deploying = World {
                $0.others = [.init(number: 1, process: .init(4242), phase: .following)]
                $0.leaves = true
            }
            _ = try await Release.Server.example.run(deploying.machine, .founder(newest: []))
            #expect(deploying.read(\.signalled).isEmpty)
            #expect(deploying.read(\.pauses).contains(Release.Server.Waits.turn))
        }

        @Test
        func `an older release that does not end is ended whole, and then named`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.stuck = true
            }
            await #expect(throws: Release.Server.Failure.unended("release 1, process 4242, still runs and holds the clone")) {
                try await Release.Server.example.run(world.machine, .founder(newest: []))
            }
            #expect(world.read(\.signalled).first == false)
            #expect(world.read(\.signalled).last == true)
            #expect(world.read(\.events).isEmpty)
        }

        @Test
        func `a normal release waits for an older one and ends none`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242)), .init(number: 3, process: .init(4243))]
                $0.leaves = true
            }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.signalled).isEmpty)
            #expect(world.read(\.pauses).first == Release.Server.Waits.turn)
        }

        @Test(arguments: ["prepare", "resolve coordination", "build", "image", "push"])
        func `a release that was ended deploys and records nothing, and says why`(_ step: String) async throws {
            let world = World { $0.ending = step }
            await #expect(throws: Release.Server.Failure.replaced("a rollback or a founder release that was started after it")) {
                try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            }
            #expect(!world.read(\.events).contains("deploy"))
            #expect(world.read(\.records).isEmpty)
            #expect(world.read(\.given) == [2])
        }

        @Test
        func `a release that was ended while its deployment runs puts nothing back`() async throws {
            let world = World {
                $0.health = [503]
                $0.ending = "asked"
            }
            await #expect(throws: Release.Server.Failure.replaced("a rollback or a founder release that was started after it")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.handovers) == [World.image(c1)])
        }

        @Test
        func `a rollback hands over the last healthy image that does not run, and marks it`() async throws {
            let bad = World { $0.healthy = [World.image("cc"), World.image("bb")] }
            #expect(try await Release.Server.example.rollback(bad.machine) == World.image("cc"))
            #expect(bad.read(\.handovers) == [World.image("cc")])
            #expect(bad.read(\.settled) == ["nothing -> \(World.image("cc"))"])

            let regretted = World { $0.healthy = [World.image("dd"), World.image("bb")] }
            #expect(try await Release.Server.example.rollback(regretted.machine) == World.image("bb"))
        }

        @Test
        func `a rollback with no other healthy image deploys nothing`() async throws {
            let world = World()
            await #expect(throws: Release.Server.Failure.unkept) { try await Release.Server.example.rollback(world.machine) }
            #expect(world.read(\.handovers).isEmpty)
        }

        @Test(arguments: [Release.Server.Ticket.Phase.building, .following])
        func `a rollback ends a release that builds or follows its deployment, and does not wait`(_ phase: Release.Server.Ticket.Phase) async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.others = [.init(number: 1, process: .init(4242), phase: phase)]
                $0.stuck = true
            }
            _ = try await Release.Server.example.rollback(world.machine)
            #expect(world.read(\.moves).first == "1 \(phase) stopped")
            #expect(!world.read(\.pauses).contains(Release.Server.Waits.turn))
        }

        @Test
        func `a rollback waits for a release that hands its image over at that moment`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.others = [.init(number: 1, process: .init(4242), phase: .handing)]
                $0.leaves = true
            }
            _ = try await Release.Server.example.rollback(world.machine)
            #expect(world.read(\.pauses).first == Release.Server.Waits.turn)
            #expect(world.read(\.signalled).isEmpty)
        }

        @Test
        func `a dry run stops before the push, deploys and records nothing, and says so`() async throws {
            let world = World()
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine, .dry) }
            #expect(world.read(\.events) == ["prepare", "commit", "build", "image"])
            #expect(failure?.step.hasPrefix("stopped before the push") == true)
        }

        @Test
        func `an image that fails its check is not pushed`() async throws {
            let world = World { $0.health = [503] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(check: .example).run(world.machine)
            }
            #expect(failure?.step == "the image failed its check; nothing was pushed")
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `a release moves only the server's own packages`() async throws {
            let world = World()
            _ = try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            #expect(world.read(\.events).prefix(4) == ["prepare", "resolve coordination,census", "commit", "build"])
        }

        @Test
        func `a release whose build fails stops, and moves no other package`() async throws {
            let world = World { $0.unbuilts = ["error: a lower package broke"] }
            await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            }
            #expect(world.read(\.events) == ["prepare", "resolve coordination", "commit", "build"])
            #expect(world.read(\.records).isEmpty)
        }

        static let broken = "/clone/.build/checkouts/coordination/Sources/A.swift:1:1: error: no type named 'Number'"

        @Test
        func `an own package that does not build stops the release, which names the order that leaves it out`() async throws {
            let world = World { $0.unbuilts = [Self.broken] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            }
            #expect(failure?.reason.contains(Self.broken) == true)
            #expect(failure?.reason.hasSuffix("give the order: without coordination") == true)
            #expect(world.read(\.events) == ["prepare", "resolve coordination,census", "commit", "build"])
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `an own package that does not resolve is named the same way`() async throws {
            let world = World { $0.unresolveds = ["error: Trait 'Time' enabled by package 'coordination' (coordination) is not declared by package 'json' (json)."] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            }
            #expect(failure?.reason.hasSuffix("give the order: without coordination") == true)
        }

        @Test(arguments: [
            "/clone/.build/checkouts/json/Sources/A.swift:1:1: error: no such module 'WHATWG_Mimesniff'",
            "[3 / 4] /clone/.build/checkouts/census/\n/clone/.build/checkouts/json/Sources/A.swift:1:1: error: no such module 'WHATWG_Mimesniff'",
            "error: 'x': product 'JSON Path' required by package 'x' target 'X' not found in package 'json'.",
        ])
        func `a package that is not the server's own and breaks the build is named with the order that moves it`(_ said: String) async throws {
            let world = World { $0.unbuilts = [said] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            }
            #expect(failure?.reason.contains("A release leaves json at what main holds") == true)
            #expect(failure?.reason.hasSuffix("give the order: update") == true)
        }

        @Test
        func `an own package that asks more of another than its pin has names both orders`() async throws {
            let world = World { $0.unresolveds = ["error: Trait 'Time' enabled by package 'coordination' (coordination) is not declared by package 'json' (json)."] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
            }
            #expect(failure?.reason.contains("give the order: update ") == true)
            #expect(failure?.reason.hasSuffix("give the order: without coordination") == true)
        }

        @Test
        func `an update is not named for an own package that breaks, or where main holds no pins`() async throws {
            let own = World { $0.unbuilts = [Self.broken] }
            let first = World {
                $0.before = nil
                $0.unbuilts = ["/clone/.build/checkouts/json/Sources/A.swift:1:1: error: no such module 'X'"]
            }
            for world in [own, first] {
                let failure = await #expect(throws: Release.Server.Failure.self) {
                    try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine)
                }
                #expect(failure?.reason.contains("give the order: update") == false)
            }
        }

        @Test
        func `a release without a package moves the others, and says what is not in it`() async throws {
            let world = World()
            let outcome = try await Release.Server.example.with(own: ["coordination", "census"]).run(world.machine, .without(["coordination"]))
            #expect(world.read(\.events) == ["prepare", "resolve census", "commit", "build", "image", "push", "deploy", "record"])
            #expect(outcome.held == ["coordination"])
            #expect(world.logged.contains("the newest coordination is not in this release"))
        }

        @Test
        func `a package that breaks while it is left out also names the own packages listed before it`() async throws {
            let world = World { $0.unbuilts = [Self.broken] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["job", "coordination", "census"]).run(world.machine, .without(["coordination"]))
            }
            #expect(failure?.reason.hasSuffix("give the order: without job coordination") == true)
        }

        @Test
        func `a release without a package that is not the server's own stops before anything resolves`() async throws {
            let world = World()
            await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination"]).run(world.machine, .without(["json"]))
            }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `only an error blames a package, by its folder or as the one that asks`() {
            #expect(Release.Server.blames("coordination", in: Self.broken))
            #expect(!Release.Server.blames("coordination", in: "/clone/.build/checkouts/coordination/Sources/A.swift:1:1: warning: unused"))
            #expect(!Release.Server.blames("json", in: "error: Trait 'Time' enabled by package 'coordination' (coordination) is not declared by package 'json' (json)."))
            #expect(!Release.Server.blames("job", in: "/clone/.build/checkouts/job-board/Sources/A.swift:1:1: error: no member"))
        }

        @Test
        func `a release whose own packages do not resolve stops, and moves no other package`() async throws {
            let world = World { $0.unresolveds = ["error: Trait 'Time' is not declared by package 'json'"] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            }
            #expect(failure?.reason.contains("error: Trait 'Time' is not declared by package 'json'") == true)
            #expect(failure?.reason.hasSuffix("give the order: update") == true)
            #expect(world.read(\.events) == ["prepare", "resolve coordination"])
        }

        @Test
        func `a release of a server with no package of its own builds the pins main holds`() async throws {
            let world = World()
            _ = try await Release.Server.example.run(world.machine)
            #expect(!world.read(\.events).contains("resolve"))
            #expect(world.logged.contains("not resolved again"))
        }

        @Test
        func `a first release, with no pins on main, takes every package at its latest`() async throws {
            let world = World { $0.before = nil }
            _ = try await Release.Server.example.with(own: ["coordination"]).run(world.machine)
            #expect(world.read(\.events).prefix(3) == ["prepare", "resolve", "commit"])
        }

        @Test
        func `an update moves every package, builds, tests, records the pins and deploys nothing`() async throws {
            let world = World()
            let pins = try await Release.Server.example.with(own: ["coordination"]).update(world.machine)
            #expect(pins == .recorded)
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "test", "build", "image", "record"])
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.read(\.handovers).isEmpty)
            #expect(world.read(\.given) == [2])
        }

        @Test
        func `a release at the commit an update tested does not build it again`() async throws {
            let world = World {
                $0.holding = [World.id("e1"): [World.id("c1")], World.id("c1"): [World.id("c0")]]
                $0.noted = [World.image("dd"): World.id("c0")]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.images).mapValues { $0.tag.map { "\($0)" } } == [World.id("c1"): World.short("c1")])
            #expect(world.read(\.pruned) == [Release.Server.kept])
            _ = try await Release.Server.example.run(world.machine, .at(World.id("c1")))
            #expect(world.read(\.built) == 1)
            #expect(world.read(\.events).filter { $0 == "image" }.count == 1)
            #expect(world.logged.contains("was built from this commit \(World.short("c1")); it is not built again"))
        }

        @Test
        func `an update that cannot make the image says so and records the pins`() async throws {
            let world = World { $0.failing = ["image": "no space left on device"] }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.read(\.images).isEmpty)
            #expect(world.logged.contains("\(World.short("c1")) keeps no image, so a release of it builds one:"))
            #expect(world.logged.contains("no space left on device"))
            #expect(world.logged.contains("time: the image took"))
        }

        @Test
        func `an update whose main moved, but not its pins, builds the newer main with them and records them there`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.commits = ["c1", "c2"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(
                world.read(\.events) == [
                    "prepare", "resolve", "commit", "test", "build", "image", "record",
                    "prepare", "join \(World.short("c1")) to \(World.short("e3"))", "place \(World.short("c1"))", "commit", "build", "record",
                ]
            )
            #expect(world.read(\.records) == [World.id("c1"), World.id("c2")])
            #expect(Array(world.read(\.images).keys) == [World.id("c1")])
            #expect(world.logged.contains("the tests ran on \(World.short("c1")) and not again"))
        }

        @Test
        func `an update whose main moved with its manifest runs the tests again before it records`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.manifests = [World.id("e3"): "another manifest"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.events).suffix(3) == ["build", "test", "record"])
            #expect(world.read(\.tested).count == 2)
        }

        @Test
        func `an update whose main moved with its pins records nothing more`() async throws {
            let world = World {
                $0.record = .moved(World.id("e3"))
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
            }
            #expect(try await Release.Server.example.update(world.machine) == .unrecorded)
            #expect(Cardinal(UInt(world.read(\.records).count)) == Release.Server.Waits.records.add.saturating(.one))
            #expect(world.logged.contains("main's own pins changed in \(World.short("e3"))"))
        }

        @Test
        func `an update whose main moved with its pins keeps the tested commit in main's history, to release by name`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
                $0.commits = ["c1", "c2"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.events).suffix(4) == ["prepare", "join \(World.short("c1")) to \(World.short("e3"))", "commit", "record"])
            #expect(world.read(\.records) == [World.id("c1"), World.id("c2")])
            #expect(world.logged.contains("give the order: at \(World.id("c1"))"))
        }

        @Test
        func `an update that does not build on the newer main keeps only what was tested`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.commits = ["c1", "c2", "c3"]
                $0.unbuilts = [nil, "error: no member"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.events).suffix(4) == ["prepare", "join \(World.short("c1")) to \(World.short("e3"))", "commit", "record"])
            #expect(world.read(\.tested).count == 1)
        }

        @Test
        func `an update whose main keeps moving stops trying`() async throws {
            let world = World { $0.record = .moved(World.id("e3")) }
            #expect(try await Release.Server.example.update(world.machine) == .unrecorded)
            #expect(Cardinal(UInt(world.read(\.records).count)) == Release.Server.Waits.records.add.saturating(Release.Server.Waits.records))
        }

        @Test
        func `an update whose tests fail records no pins and names the pins that moved`() async throws {
            let world = World {
                $0.resolutions = [[World.pin("json", "b2")]]
                $0.untested = "error: a law broke"
            }
            await #expect(
                throws: Release.Server.Failure.untested("The pins that moved since the last release:\njson: \(World.short("a1")) → \(World.short("b2"))\nerror: a law broke")
            ) {
                try await Release.Server.example.update(world.machine)
            }
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "test"])
            #expect(world.read(\.images).isEmpty)
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `an update whose build fails records no pins`() async throws {
            let world = World { $0.unbuilt = "error: no member" }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.update(world.machine) }
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "test", "build"])
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `an update resolves the web client before its tests and builds it beside the binary`() async throws {
            let world = World()
            #expect(try await Release.Server.paged.update(world.machine) == .recorded)
            let events = world.read(\.events)
            #expect(events.filter { $0 != "build client" } == ["prepare", "resolve", "commit", "resolve client", "test", "build", "image", "record"])
            let client = try #require(events.firstIndex(of: "build client"))
            #expect(events[..<client].contains("test") && events[client...].contains("image"))
            for step in ["the fetch", "the resolve", "the web client's resolve", "the tests", "the Linux build", "the web client's build", "the image"] {
                #expect(world.logged.contains("time: \(step) took"))
            }
        }

        @Test
        func `an update whose web client does not resolve runs no test and builds nothing`() async throws {
            let world = World { $0.unresolvedClient = "error: no such commit" }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.paged.update(world.machine) }
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "resolve client"])
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `an update of a server with no web client logs no step for it`() async throws {
            let world = World()
            _ = try await Release.Server.example.update(world.machine)
            #expect(!world.logged.contains("web client"))
        }

        @Test
        func `an update that moves nothing builds and records nothing`() async throws {
            let world = World { $0.committed = "e1" }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.events) == ["prepare", "resolve", "commit"])
        }

        @Test
        func `an update runs the tests beside a throwaway database and removes it`() async throws {
            let world = World { $0.untested = "error: a law broke" }
            let server = try Release.Server.example.with(check: .example)
            await #expect(throws: Release.Server.Failure.self) { try await server.update(world.machine) }
            #expect(
                world.read(\.tested).first?.map { "\($0.key)=\($0.value)" }.sorted() == [
                    "POSTGRES_DB=\(try Release.Server.Check.example.database.name)",
                    "POSTGRES_HOST=127.0.0.1",
                    "POSTGRES_PORT=49000",
                    "POSTGRES_USER=postgres",
                ]
            )
            let events = world.read(\.events)
            #expect(events.contains { $0.hasPrefix("start check-product-database") })
            #expect(events.last?.hasPrefix("remove") == true)
            #expect(world.read(\.started).first?.environment[try .init("POSTGRES_INITDB_ARGS")] == "--set max_locks_per_transaction=1024")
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
            #expect(Cardinal(UInt(world.read(\.pauses).count)) == Release.Server.Waits.start.add.saturating(Release.Server.Waits.start))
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
        func `a request after the deploy that answers as expected releases and records the pins`() async throws {
            let world = World { $0.live = ["https://product.example/coordination/mcp": .init(status: .unauthorized)] }
            let outcome = try await Release.Server.probed.run(world.machine)
            #expect(outcome.pins == .recorded)
            #expect(world.read(\.handovers) == [World.image(c1)])
            #expect(world.logged.contains("https://product.example/coordination/mcp (POST /coordination/mcp) answers 401"))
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
            let server = try Release.Server.example.with(own: ["json", "http-router"])
            await #expect(
                throws: Release.Server.Failure.unbuilt(
                    "The pins that moved since the last release:\njson: \(World.short("a1")) → f42ecd5\nhttp-router: new → \(World.short("b1"))\nerror: no member rename"
                )
            ) {
                try await server.run(world.machine)
            }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `a clone of another repository that was replaced is named in the log`() async throws {
            let world = World { $0.replaced = "https://example.com/old" }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.logged.contains("the clone was of https://example.com/old"))
        }

        @Test
        func `each local change the clone discarded is named in the log`() async throws {
            let world = World { $0.discarded = ["Sources/Edited.swift"] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.logged.contains("discarded a local change in the clone: Sources/Edited.swift"))
        }

        @Test
        func `an image built from this commit is pushed again without a build`() async throws {
            let world = World { $0.kept = OCI.Distribution.Reference(rawValue: "ghcr.io/owner/product:c0") }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == World.image("c0"))
            #expect(world.read(\.built) == 0)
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
        func `a push the registry refuses once is tried again and releases`() async throws {
            let world = World { $0.unpushes = ["denied: requested access to the resource is denied"] }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == World.image(c1))
            #expect(world.read(\.events).filter { $0 == "push" }.count == 2)
            #expect(world.logged.contains("the registry refused the push"))
        }

        @Test
        func `a push the registry refuses every time says how often it was tried`() async throws {
            let world = World { $0.unpushed = "error from registry: denied" }
            let server = try Release.Server.example
            do throws(Release.Server.Failure) {
                _ = try await server.run(world.machine)
                Issue.record("released")
            } catch {
                #expect(error.reason.contains("error from registry: denied"))
                #expect(error.reason.contains("the push was tried 3 times"))
            }
            #expect(world.read(\.events).filter { $0 == "push" }.count == 3)
        }

        @Test
        func `a push that no sign-in was accepted for is not tried again`() async throws {
            let world = World { $0.unpushed = "unauthorized: authentication required" }
            let server = try Release.Server.example
            await #expect(throws: Release.Server.Failure.unpushed("unauthorized: authentication required")) {
                try await server.run(world.machine)
            }
            #expect(world.read(\.events).filter { $0 == "push" }.count == 1)
        }

        @Test
        func `the same order goes on from a built image only where its commit stays`() {
            let commit = Release.Server.Commit(id: World.id("c1"))
            #expect(Release.Server.again(commit, .at(commit.id), [])?.contains("give the same order again") == true)
            #expect(Release.Server.again(commit, .normal, ["moved"]) == nil)
        }

        @Test
        func `the time of each phase is logged`() async throws {
            let world = World()
            _ = try await Release.Server.paged.run(world.machine)
            #expect(world.read(\.events).filter { ["resolve client", "build client"].contains($0) } == ["resolve client", "build client"])
            #expect(world.read(\.events).contains("build"))
            for phase in [
                "the fetch", "the update", "the Linux build", "the web client's resolve", "the web client's build", "the image", "the push", "the deployment", "the health check", "the release",
            ] {
                #expect(world.logged.contains("time: \(phase) took"))
            }
        }

        @Test
        func `a release whose main moved, but not its pins, records them there without another build`() async throws {
            let world = World { $0.recording = [.moved(World.id("e3")), .recorded] }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.pins == .recorded)
            #expect(world.read(\.built) == 1)
        }

        @Test
        func `a release whose main moved with its pins merges what it built and keeps main's pins`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
                $0.commits = ["c1", "c2"]
            }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.pins == .unrecorded)
            #expect(outcome.commit == World.id("c1"))
            #expect(world.read(\.records) == [World.id("c1"), World.id("c2")])
            #expect(world.read(\.events).suffix(4) == ["prepare", "join \(World.short("c1")) to \(World.short("e3"))", "commit", "record"])
            #expect(world.logged.contains("main holds \(World.short("c1")) in its history"))
        }

        @Test
        func `a release whose main keeps moving deploys and says that it did not record`() async throws {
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
