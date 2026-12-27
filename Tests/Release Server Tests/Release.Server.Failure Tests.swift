#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Failure Tests` {
        let c1 = World.short("c1")

        static func failure(_ world: World, _ mode: Release.Server.Mode = .normal, of server: Release.Server? = nil) async throws -> Release.Server.Failure? {
            let server = try server ?? Release.Server.example
            return await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine, mode) }
        }

        @Test
        func `a clone that cannot be made main stops a release and an update, with the cause`() async throws {
            let world = World { $0.failing = ["prepare": "fatal: no space left"] }
            #expect(try await Self.failure(world) == .unfetched("fatal: no space left"))
            await #expect(throws: Release.Server.Failure.unfetched("fatal: no space left")) { try await Release.Server.example.update(world.machine) }
            #expect(Release.Server.Failure.unfetched("x").step == "the clone could not be made exactly main")
        }

        @Test
        func `a named commit that cannot be checked out stops the release before it builds`() async throws {
            let named = World.id("c5")
            let world = World {
                $0.holding = [World.id("e1"): [named]]
                $0.failing = ["checkout \(World.short("c5"))": "fatal: unable to read tree"]
            }
            #expect(try await Self.failure(world, .back(named)) == .unfetched("fatal: unable to read tree"))
            #expect(!world.read(\.events).contains("build"))
        }

        @Test
        func `an image that is not made stops the release before the push`() async throws {
            let world = World { $0.failing = ["image": "error: no Dockerfile"] }
            let failure = try await Self.failure(world)
            #expect(failure == .unpackaged("error: no Dockerfile"))
            #expect(failure?.step == "the image was not made; nothing was pushed")
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `an update whose packages do not resolve records nothing, and says so`() async throws {
            let world = World { $0.unresolveds = ["error: no such trait"] }
            await #expect(throws: Release.Server.Failure.unresolved("error: no such trait")) { try await Release.Server.example.update(world.machine) }
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `a failure says in its first line what was left as it was`() {
            #expect(Release.Server.Failure.untested("x").step == "the server's tests failed; no pins were recorded")
            #expect(Release.Server.Failure.premature("x").step == "a release this one depends on is not live yet; nothing was built")
            #expect(Release.Server.Failure.unreleasable("x").step == "the named commit is not released; nothing was built")
            #expect(Release.Server.Failure.refused("x").step == "the host refused the image; what ran before still runs")
            #expect(Release.Server.Failure.replaced("a rollback").step == "replaced by a rollback")
            #expect(Release.Server.Failure.unstarted(commit: nil, said: "").step.hasPrefix("the host took commit (none) twice"))
            #expect(Release.Server.Failure.undeployed(deployment: "d", state: "FAIL", image: World.image("a1"), previous: nil).step.hasSuffix("what ran before: nothing"))
        }

        @Test
        func `a release goes on when the commit is not noted or the image not marked, and says both`() async throws {
            let world = World { $0.failing = ["keep": "read-only file system", "settle": "no such image"] }
            #expect(try await Release.Server.example.run(world.machine).pins == .recorded)
            #expect(world.logged.contains("the commit of \(World.image(c1)) was not noted, so a named release over it needs `back`:\nread-only file system"))
            #expect(world.logged.contains("the image could not be marked as healthy for a rollback:\nno such image"))
        }

        @Test
        func `an image that is live already is not kept as the one before itself`() async throws {
            let world = World { $0.healthy = [World.image(World.short("c1"))] }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.settled) == ["nothing -> \(World.image(c1))"])
        }

        @Test
        func `a server without its own database check passes over nothing: the check's time is logged where there is one`() async throws {
            let world = World { $0.migrations = ["a: 1", "a: 1"] }
            let check = Release.Server.Check(database: .init("site"), variable: try .init("DATABASE_URL"), requests: [])
            _ = try await Release.Server.example.with(check: check).run(world.machine)
            #expect(world.logged.contains("time: the check took"))
        }

        @Test
        func `founder mode goes on over an image that does not start, and says that the migrations are not known`() async throws {
            let world = World { $0.failing = ["start check-product-server": "no such image"] }
            _ = try await Release.Server.example.with(check: .example).run(world.machine, .founder(newest: []))
            #expect(world.logged.contains("Why it is not known: the image failed its check; nothing was pushed:\nthe image did not start:\nno such image"))
            #expect(world.read(\.handovers) == [World.image(c1)])
        }

        @Test
        func `a package cannot stay at pins that main does not hold`() async throws {
            let world = World { $0.before = nil }
            let failure = try await Self.failure(world, .without(["coordination"]), of: .example.with(own: ["coordination"]))
            #expect(failure == .unresolved("main holds no pins yet, so no package can stay at them"))
        }

        @Test
        func `text that is no image tag stops the release`() {
            #expect(throws: Release.Server.Failure.unpackaged("a b is no image tag")) { try Release.Server.example.tagged("a b") }
        }

        @Test
        func `a founder release does not end an older one that began to deploy at that moment`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.refusing = ["1 building stopped"]
                $0.leaves = true
            }
            _ = try await Release.Server.example.run(world.machine, .founder(newest: []))
            #expect(world.read(\.signalled).isEmpty)
            #expect(!world.logged.contains("ended release"))
        }
    }
#endif
