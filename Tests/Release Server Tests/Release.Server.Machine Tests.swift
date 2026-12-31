#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Machine Tests` {
        static let replaced = Release.Server.Failure.replaced("a rollback or a founder release that was started after it")

        @Test
        func `a release that gets no ticket goes on, and says that it waits for no other`() async throws {
            let line = "no ticket could be taken in the release queue; this release does not wait for others"
            let world = World { $0.ticket = nil }
            #expect(try await Release.Server.example.run(world.machine).pins == .recorded)
            #expect(world.logged.contains(line))
            let ticketed = World()
            _ = try await Release.Server.example.run(ticketed.machine)
            #expect(!ticketed.logged.contains(line))
        }

        @Test
        func `a named release that is ended while it fetches checks nothing out`() async throws {
            let named = World.id("c5")
            let world = World {
                $0.holding = [World.id("e1"): [named]]
                $0.ending = "prepare"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(world.machine, .back(named)) }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `a release that is ended while it fetches resolves nothing`() async throws {
            let world = World { $0.ending = "prepare" }
            await #expect(throws: Self.replaced) { try await Release.Server.example.with(own: ["coordination"]).run(world.machine) }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `a release that is ended before its push pushes nothing`() async throws {
            let world = World { $0.ending = "image" }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(world.machine) }
            #expect(world.read(\.events) == ["prepare", "commit", "build", "image"])
        }

        @Test
        func `a release that is ended before its required tests runs none`() async throws {
            let world = World { $0.ending = "image" }
            await #expect(throws: Self.replaced) { try await Release.Server.example.with(required: ["Page Tests"]).run(world.machine) }
            #expect(world.read(\.events).last == "image")
        }

        @Test
        func `a step that fails because its release was ended is not named as the failure`() async throws {
            let world = World {
                $0.ending = "push"
                $0.unpushed = "denied"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(world.machine) }
            let update = World {
                $0.ending = "test"
                $0.untested = "terminated"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.update(update.machine) }
        }

        @Test
        func `a release that is ended while it waits for an older one stops waiting`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.ending = "pause"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(world.machine) }
            #expect(world.read(\.events).isEmpty)
        }

        @Test
        func `a release that is ended while its deployment runs or its server starts looks no further`() async throws {
            let deploying = World {
                $0.states = [.working]
                $0.ending = "pause"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(deploying.machine) }
            #expect(deploying.read(\.pauses).count == 1)
            let starting = World {
                $0.health = [503]
                $0.ending = "asked"
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(starting.machine) }
            #expect(starting.read(\.pauses).count == 1)
        }

        @Test
        func `a release that is ended while the image before it is put back records nothing`() async throws {
            let image = World.image(World.short("c1"))
            let world = World {
                $0.health = [503]
                $0.states = [.running, .working]
                $0.endingAfter = 22
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.run(world.machine) }
            #expect(world.read(\.handovers) == [image, World.image("dd")])
            #expect(world.read(\.records).isEmpty)
        }

        @Test(arguments: ["commit", "build", "test", "image"])
        func `an update that is ended takes no step after the one that runs`(_ step: String) async throws {
            let world = World { $0.ending = step }
            await #expect(throws: Self.replaced) { try await Release.Server.example.update(world.machine) }
            #expect(world.read(\.events).last == step)
        }

        @Test
        func `an update that is ended while main moves puts nothing more on main`() async throws {
            let world = World {
                $0.ending = "record"
                $0.record = .moved(World.id("e3"))
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
            }
            await #expect(throws: Self.replaced) { try await Release.Server.example.update(world.machine) }
            #expect(world.read(\.records) == [World.id("c1")])
        }

        @Test
        func `an update waits for an older release`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.leaves = true
            }
            _ = try await Release.Server.example.update(world.machine)
            #expect(world.read(\.pauses) == [Release.Server.Waits.turn])
        }

        @Test
        func `each look at the deployment and at the health address waits a fixed time first`() async throws {
            let interval = Release.Server.Waits.interval
            let world = World {
                $0.states = [.working, .working, .running]
                $0.health = [503, 503, 200]
            }
            _ = try await Release.Server.example.run(world.machine)
            #expect(world.read(\.pauses) == [interval, interval, interval, interval])
        }

        @Test
        func `a request after the deploy that answers otherwise is asked again after a fixed time`() async throws {
            let world = World {
                $0.live = ["https://product.example/coordination/mcp": .init(status: .serviceUnavailable)]
                $0.healthy = []
                $0.running = nil
            }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.probed.run(world.machine) }
            let interval = Release.Server.Waits.interval
            #expect(world.read(\.pauses) == [interval, interval, interval, interval])
        }

        @Test
        func `an image put back whose deployment fails is not said to run again`() async throws {
            let world = World {
                $0.health = Array(repeating: 503, count: 20) + [200]
                $0.states = [.running, .failed("FAIL")]
            }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine) }
            #expect(failure?.reason.contains("putting back \(World.image("dd")) failed") == true)
        }

        @Test
        func `a push is tried a fixed number of times`() async throws {
            let world = World { $0.unpushed = "timeout" }
            await #expect(throws: Release.Server.Failure.unpushed("timeout")) { try await Release.Server.example.run(world.machine) }
            #expect(world.read(\.events).filter { $0 == "push" }.count == 3)
            #expect(world.logged.contains("failed; trying again after 3 s:\ntimeout"))
        }

        @Test
        func `the commit of a release says which packages were resolved`() async throws {
            let own = World()
            _ = try await Release.Server.example.with(own: ["coordination"]).run(own.machine)
            #expect(own.read(\.messages) == [Release.Server.owned])
            let all = World { $0.before = nil }
            _ = try await Release.Server.example.with(own: ["coordination"]).run(all.machine)
            #expect(all.read(\.messages) == [Release.Server.resolution])
        }
    }
#endif
