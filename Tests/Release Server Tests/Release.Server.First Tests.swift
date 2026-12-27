#if Server
    import Kernel
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.First Tests` {
        @Test
        func `the first release of a server, with nothing before it, says so`() async throws {
            let world = World {
                $0.healthy = []
                $0.running = nil
                $0.unlisted = 1
            }
            let outcome = try await Release.Server.example.run(world.machine)
            #expect(outcome.previous == nil)
            #expect(world.logged.contains("(running: nothing)"))
            #expect(world.logged.contains("before it: nothing"))
            #expect(world.logged.contains("the host's deployments could not be read; looking again:\nnot logged in"))
        }

        @Test
        func `a rollback to the only healthy image, with nothing running, says so`() async throws {
            let world = World { $0.running = nil }
            #expect(try await Release.Server.example.rollback(world.machine) == World.image("dd"))
            #expect(world.logged.contains("rolled back to \(World.image("dd")); before it: nothing"))
        }

        @Test
        func `an older release whose process is not known is named so, also when it does not end`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: nil)]
                $0.stuck = true
            }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine, .founder(newest: [])) }
            #expect(failure?.reason.contains("release 1, process unknown, still runs") == true)
            #expect(world.logged.contains("an older release of this product runs (process unknown)"))
        }

        @Test
        func `an update of a server that holds no pins yet takes every package as new`() async throws {
            let world = World { $0.before = nil }
            _ = try await Release.Server.example.update(world.machine)
            #expect(world.logged.contains("json: new → a100000"))
        }

        @Test
        func `a missing token without an account is named by its service alone`() async throws {
            let example = try Release.Server.example
            let server = Release.Server(
                product: example.product,
                repository: example.repository,
                image: example.image,
                health: example.health,
                toolchain: example.toolchain,
                platform: example.platform,
                database: example.database,
                publication: .init(repository: try .init("https://github.com/owner/texts"), files: [], subject: ["legal", "version"], token: .init(service: "texts-release", account: nil))
            )
            let world = World { $0.published = .success(.tokenless) }
            _ = try await server.run(world.machine)
            #expect(world.logged.contains("the login keychain holds no item of service texts-release"))
        }

        @Test
        func `the unknown ledger keeps an image and still knows no commit of it`() throws {
            let ledger = Release.Server.Ledger.unknown
            try ledger.keep(World.image("dd"), commit: World.id("c1"))
            #expect(ledger.commit(of: World.image("dd")) == nil)
        }

        @Test
        func `two pins of one package count once`() {
            #expect(Release.Server.Pin.moved(from: [World.pin("json", "a1"), World.pin("json", "b1")], to: [World.pin("json", "a1")]).isEmpty)
        }

        @Test
        func `a failure's step is its first line, without the colon`() {
            let failure = Release.Server.Failure.unstarted(commit: World.id("c1"), said: "nothing")
            #expect(failure.reason.contains("the host took commit \(World.id("c1")) twice"))
            #expect(Release.Server.Failure.unpushed("denied").step == "the registry refused the image; nothing was deployed")
            #expect(Release.Server.Failure.unkept.step == Release.Server.Failure.unkept.reason)
        }
    }
#endif
