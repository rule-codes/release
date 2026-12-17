#if Server
    import Synchronization
    import Testing
    @testable import Release_Server

    final class World: Sendable {
        struct State: Sendable {
            var head = "h1"
            var newest = "h1"
            var discarded: [String] = []
            var before: String? = World.resolved(["json": "a1"])
            var resolutions: [[Release.Server.Pin]] = [[.init(identity: "json", revision: "a1")]]
            var resolved = 0
            var unbuilt: String?
            var unbuilts: [String?] = []
            var fresh = false
            var runs: [Release.Server.Workflow.Run] = [.green(address: "https://example.com/run/1")]
            var published: [String] = []
            var untested: String?
            var tested = 0
            var built = 0
            var census: Release.Server.Answer = .init(status: nil, failure: "unreachable")
            var kept: String?
            var unpushed: String?
            var refused: String?
            var handovers: [String] = []
            var starts: [Swift.Bool] = [true]
            var states: [Release.Server.Deployment.State] = [.running]
            var deployments: [Release.Server.Deployment] = [.init(id: "d0", commit: "c0", state: .running)]
            var health: [Int] = [200]
            var asked: [String] = []
            var record: Release.Server.Record = .recorded
            var records: [String] = []
            var pruned: [Int] = []
            var others: [Release.Server.Ticket] = []
            var given: [Int] = []
            var pauses: [Swift.Duration] = []
            var log: [String] = []
            var events: [String] = []
        }

        let state: Mutex<State>

        init(_ change: (inout State) -> Void = { _ in }) {
            var state = State()
            change(&state)
            self.state = Mutex(state)
        }

        static func resolved(_ pins: [String: String]) -> String {
            let entries = pins.sorted { $0.key < $1.key }.map {
                #"{"identity":"\#($0.key)","kind":"remoteSourceControl","location":"https://example.com/\#($0.key)","state":{"branch":"main","revision":"\#($0.value)"}}"#
            }
            return #"{"originHash":"x","pins":[\#(entries.joined(separator: ","))],"version":3}"#
        }

        func read<T: Sendable>(_ body: (State) -> T) -> T { state.withLock { body($0) } }

        func note(_ event: String) { state.withLock { $0.events.append(event) } }

        var machine: Release.Server.Machine {
            .init(
                source: .init(
                    prepare: { _ in
                        self.note("prepare")
                        return self.read { .init(head: $0.head, discarded: $0.discarded) }
                    },
                    commit: { _ in
                        self.note("commit")
                        return .init(id: "c1", short: "c1", tree: "t1")
                    },
                    newest: { _ in self.read(\.newest) },
                    follows: { input in input.later == input.earlier || input.later == "h2" },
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
                    resolve: { input in
                        self.note("resolve" + (input.only.isEmpty ? "" : " " + input.only.joined(separator: ",")))
                        return self.state.withLock { state in
                            let index = Swift.min(state.resolved, state.resolutions.count - 1)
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
                    test: { _ throws(Release.Server.Cause) in
                        self.note("test")
                        if let failure = self.read(\.untested) { throw .init(failure) }
                        self.state.withLock { $0.tested += 1 }
                        return ["Test run with 3 tests passed"]
                    }
                ),
                registry: .init(
                    kept: { _ in self.read(\.kept) },
                    build: { _ in self.note("image") },
                    push: { input throws(Release.Server.Cause) in
                        self.note("push")
                        if let failure = self.read(\.unpushed) { throw .init(failure) }
                        return "ghcr.io/owner/product@sha256:\(input.tag.split(separator: ":").last ?? "")"
                    },
                    prune: { input in self.state.withLock { $0.pruned.append(input.count) } }
                ),
                engine: .init(
                    network: { _ in },
                    start: { _ in },
                    execute: { _ in },
                    address: { _ in "127.0.0.1:49000" },
                    running: { _ in true },
                    log: { _ in "" },
                    remove: { _ in }
                ),
                web: .init { input in
                    let address = input.question.address
                    if address.hasPrefix(Release.Server.Census.address) { return self.read(\.census) }
                    return self.state.withLock { state in
                        state.asked.append(address)
                        let code = state.health.count > 1 ? state.health.removeFirst() : state.health[0]
                        return .init(status: .init(code))
                    }
                },
                host: .init(
                    running: { _ in "ghcr.io/owner/product@sha256:old" },
                    deploy: { input throws(Release.Server.Cause) in
                        self.note("deploy")
                        if let failure = self.read(\.refused) { throw .init(failure) }
                        return self.state.withLock { state in
                            let commit = "k\(state.handovers.count + 1)"
                            state.handovers.append(input.image)
                            let starts = state.starts.count > 1 ? state.starts.removeFirst() : state.starts[0]
                            if starts { state.deployments.append(.init(id: "d\(state.handovers.count)", commit: commit, state: .working)) }
                            return .init(commit: commit, said: starts ? "" : "push said nothing")
                        }
                    },
                    deployments: { _ in
                        self.state.withLock { state in
                            if let last = state.deployments.last, last.state == .working {
                                let next = state.states.count > 1 ? state.states.removeFirst() : state.states[0]
                                state.deployments[state.deployments.count - 1] = .init(id: last.id, commit: last.commit, state: next)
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
                log: { line in self.state.withLock { $0.log.append(line) } },
                gate: .init(
                    publish: { input in self.state.withLock { $0.published.append(input.branch) } },
                    run: { _ in self.state.withLock { $0.runs.count > 1 ? $0.runs.removeFirst() : $0.runs[0] } },
                    remove: { input in self.note("remove \(input.branch)") }
                )
            )
        }

        var logged: String { read { $0.log.joined(separator: "\n") } }
    }

    extension Release.Server {
        static let example = Release.Server(
            product: "product",
            repository: "https://github.com/owner/product.git",
            image: "ghcr.io/owner/product",
            health: "https://product.example/health",
            toolchain: .init(version: "6.4.2", sdk: "sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc")
        )
    }

    @Suite
    struct `Release.Server Tests` {
        @Test
        func `a healthy release builds once, pushes, deploys, records its pins once the deployment started, and keeps three images`() async throws {
            let world = World()
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome == .init(commit: "c1", image: "ghcr.io/owner/product@sha256:c1", previous: "ghcr.io/owner/product@sha256:old", recorded: true))
            #expect(world.read(\.events) == ["prepare", "resolve", "commit", "build", "test", "image", "push", "deploy", "record"])
            #expect(world.read(\.records) == ["c1"])
            #expect(world.read(\.pruned) == [Release.Server.kept])
            #expect(world.read(\.given) == [2])
            #expect(world.read(\.asked) == ["https://product.example/health"])
        }

        @Test
        func `a server that names its own packages takes only their newest when every package was updated within a day`() async throws {
            let world = World { $0.fresh = true }
            let server = Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                own: ["coordination", "census"]
            )
            _ = try await server.run(world.machine)
            #expect(world.read(\.events).prefix(4) == ["prepare", "resolve coordination,census", "commit", "build"])
        }

        @Test
        func `a server that names its own packages updates every package once a day, and keeps the last pins when that does not build`() async throws {
            let world = World { $0.unbuilts = ["error: a lower package broke"] }
            let server = Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                own: ["coordination"]
            )
            _ = try await server.run(world.machine)
            #expect(world.read(\.events).prefix(6) == ["prepare", "resolve", "commit", "build", "resolve coordination", "commit"])
            #expect(world.logged.contains("this route failed, so the release tries the pins of the last release with the newest coordination"))
        }

        @Test
        func `own packages that need a newer lower package fall to updating every package`() async throws {
            let world = World {
                $0.fresh = true
                $0.unbuilts = ["error: no member"]
            }
            let server = Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                own: ["coordination"]
            )
            _ = try await server.run(world.machine)
            #expect(world.read(\.events).prefix(6) == ["prepare", "resolve coordination", "commit", "build", "resolve", "commit"])
        }

        @Test
        func `a server that names its tests ships only once they are green on the commit of its pins, and does not test here`() async throws {
            let world = World { $0.runs = [.waiting, .green(address: "https://example.com/run/2")] }
            let server = Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                tests: ".github/workflows/tests.yml"
            )
            _ = try await server.run(world.machine)
            #expect(world.read(\.published) == ["release/c1"])
            #expect(!world.read(\.events).contains("test"))
            #expect(world.read(\.events).contains("remove release/c1"))
            #expect(world.logged.contains("is green on c1, the pins that ship: https://example.com/run/2"))
        }

        @Test
        func `a red run of the tests releases nothing and names the run`() async {
            let world = World { $0.runs = [.red(address: "https://example.com/run/3")] }
            let server = Release.Server(
                product: "product",
                repository: Release.Server.example.repository,
                image: Release.Server.example.image,
                health: Release.Server.example.health,
                toolchain: Release.Server.example.toolchain,
                tests: ".github/workflows/tests.yml"
            )
            await #expect(throws: Release.Server.Failure.untested(".github/workflows/tests.yml is red on c1, the pins this release would ship: https://example.com/run/3")) {
                try await server.run(world.machine)
            }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `the listing of gh reads as waiting, green or red`() {
            #expect(Release.Server.Workflow.Run.listed("[]") == .waiting)
            #expect(Release.Server.Workflow.Run.listed(#"[{"status":"in_progress","conclusion":"","url":"u"}]"#) == .waiting)
            #expect(Release.Server.Workflow.Run.listed(#"[{"status":"completed","conclusion":"success","url":"u"}]"#) == .green(address: "u"))
            #expect(Release.Server.Workflow.Run.listed(#"[{"status":"completed","conclusion":"failure","url":"u"}]"#) == .red(address: "u"))
        }

        @Test
        func `a handover the host starts no deployment of is made once more, and a second silence fails with what the host said, unrecorded`() async {
            let world = World { $0.starts = [false] }
            await #expect(throws: Release.Server.Failure.unstarted(commit: "k2", said: "push said nothing\n--- the second handover:\npush said nothing")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.handovers).count == 2)
            #expect(world.read(\.records).isEmpty)
            #expect(world.read(\.pauses).count == 2 * Release.Server.Waits.start)
        }

        @Test
        func `a second handover that starts a deployment releases`() async throws {
            let world = World { $0.starts = [false, true] }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.recorded)
            #expect(world.read(\.handovers).count == 2)
            #expect(world.logged.contains("the host started no deployment of k1"))
        }

        @Test
        func `a deployment the host stops fails with its id and state, and its pins are recorded, because it started`() async {
            let world = World { $0.states = [.working, .failed("FAIL")] }
            await #expect(throws: Release.Server.Failure.undeployed(deployment: "d1", state: "FAIL", image: "ghcr.io/owner/product@sha256:c1", previous: "ghcr.io/owner/product@sha256:old")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.records) == ["c1"])
        }

        @Test
        func `a running deployment whose health address never answers 200 fails with the answer, and its pins are recorded`() async {
            let world = World { $0.health = [503] }
            await #expect(
                throws: Release.Server.Failure.unhealthy(
                    image: "ghcr.io/owner/product@sha256:c1",
                    previous: "ghcr.io/owner/product@sha256:old",
                    answer: "503 after \(Release.Server.Waits.health) asks"
                )
            ) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.records) == ["c1"])
        }

        @Test
        func `a health address that answers after a new instance's first 503s is waited for`() async throws {
            let world = World { $0.health = [503, 503, 200] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.asked).count == 3)
        }

        @Test
        func `the host refusing the image fails with what it said, before anything is recorded`() async {
            let world = World { $0.refused = "remote: unauthorized" }
            await #expect(throws: Release.Server.Failure.refused("remote: unauthorized")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `a failed build names each pin that moved since the last release`() async {
            let world = World {
                $0.resolutions = [[.init(identity: "json", revision: "f42ecd5aaaa"), .init(identity: "http-router", revision: "b1")]]
                $0.unbuilt = "error: no member rename"
            }
            await #expect(throws: Release.Server.Failure.unbuilt("error: no member rename\nThe pins that moved since the last release:\njson: a1 → f42ecd5\nhttp-router: new → b1")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `each local change the clone discarded is named in the log`() async throws {
            let world = World { $0.discarded = ["Sources/Edited.swift"] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.logged.contains("discarded a local change in the clone: Sources/Edited.swift"))
        }

        @Test
        func `a red check in census stops the release before anything is built`() async {
            let world = World { $0.census = .init(status: .ok, body: #"{"checks":[{"kind":"linux","head":"h1","state":"red","detail":"a test failed"}]}"#) }
            await #expect(throws: Release.Server.Failure.untested("census's linux check of h1 is red; nothing was built:\na test failed")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a green check in census of a later head stands for the tests, which do not run`() async throws {
            let world = World { $0.census = .init(status: .ok, body: #"{"checks":[{"kind":"linux","head":"h2","state":"green","run":"r"}]}"#) }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.tested) == 0)
            #expect(world.read(\.built) == 1)
        }

        @Test
        func `an image built from this tree is pushed again without a build or tests`() async throws {
            let world = World { $0.kept = "ghcr.io/owner/product:c0" }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.image == "ghcr.io/owner/product@sha256:c0")
            #expect(world.read(\.built) == 0)
            #expect(world.read(\.tested) == 0)
        }

        @Test
        func `a release that a newer ticket follows is replaced before it builds`() async {
            let world = World { $0.others = [.init(number: 3, process: "4242")] }
            await #expect(throws: Release.Server.Failure.replaced("the release queued after it as ticket 3, by process 4242")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.given) == [2])
            #expect(world.read(\.events).isEmpty)
        }

        @Test
        func `a release whose main has a newer head is replaced before it builds`() async {
            let world = World { $0.newest = "h9" }
            await #expect(throws: Release.Server.Failure.replaced("the release of main's newer head h9")) {
                try await Release.Server.example.run(world.machine)
            }
            #expect(world.read(\.built) == 0)
        }

        @Test
        func `a release whose main moved since the fetch deploys and says that it did not record`() async throws {
            let world = World { $0.record = .moved("h3") }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(!outcome.recorded)
            #expect(world.logged.contains("main moved to h3 since the fetch"))
        }

        @Test
        func `the pins of a resolution are read, and those that moved are named`() {
            let before = Release.Server.Pin.pins(in: World.resolved(["json": "a1", "path": "p1"]))
            #expect(before == [.init(identity: "json", revision: "a1"), .init(identity: "path", revision: "p1")])
            let after = [Release.Server.Pin(identity: "json", revision: "a2"), .init(identity: "path", revision: "p1")]
            #expect(Release.Server.Pin.moved(from: before, to: after) == ["json: a1 → a2"])
            #expect(Release.Server.Pin.pins(in: "not json").isEmpty)
        }

        @Test
        func `census names a GitHub remote by its owner and name, and holds no other remote`() {
            #expect(Release.Server.Census.repository(of: "https://github.com/rule-works/rule-codes-host.git") == "rule-works/rule-codes-host")
            #expect(Release.Server.Census.repository(of: "git@github.com:owner/name") == "owner/name")
            #expect(Release.Server.Census.repository(of: "https://example.com/owner/name.git") == nil)
        }
    }
#endif
