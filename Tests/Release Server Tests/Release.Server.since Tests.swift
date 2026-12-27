#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.since Tests` {
        static let named = World.id("c5")
        static let live = World.id("c4")

        static func world(_ change: (inout World.State) -> Void = { _ in }) -> World {
            World {
                $0.holding = [World.id("e1"): [Self.named, Self.live], Self.named: [Self.live]]
                $0.noted = [World.image("dd"): Self.live]
                change(&$0)
            }
        }

        @Test
        func `a named commit is released on its own package list, with nothing newer resolved, committed or recorded`() async throws {
            let world = Self.world()
            let outcome = try await Release.Server.example.with(own: ["json"]).run(world.machine, .at(Self.named))
            #expect(outcome.commit == Self.named)
            #expect(outcome.pins == .recorded)
            let events = world.read(\.events)
            #expect(events.contains("checkout \(World.short("c5"))"))
            #expect(!events.contains { $0.hasPrefix("resolve") || $0 == "commit" || $0 == "record" })
            #expect(world.read(\.noted).values.contains(Self.named))
        }

        @Test
        func `a release without a named commit resolves, commits, records and checks nothing out as before`() async throws {
            let world = World()
            let outcome = try await Release.Server.example.with(own: ["json"]).run(world.machine)
            #expect(outcome.commit == World.id("c1"))
            #expect(world.read(\.events).prefix(5) == ["prepare", "resolve json", "commit", "build", "image"])
            #expect(world.read(\.events).contains("record"))
            #expect(!world.read(\.events).contains { $0.hasPrefix("checkout") })
        }

        @Test
        func `the time of a step is its whole seconds, and one too long to count is said to be so`() {
            #expect(Release.Server.time(from: .milliseconds(500), to: .milliseconds(2_499)) == "1 s")
            #expect(Release.Server.time(from: .milliseconds(500), to: .milliseconds(2_500)) == "2 s")
            let longest = Swift.Duration(attoseconds: .max)
            #expect(Release.Server.time(from: .zero, to: longest) == "\(Int128.max / 1_000_000_000_000_000_000) s")
            #expect(Release.Server.time(from: .init(attoseconds: -1), to: longest) == "longer than can be counted")
        }

        @Test
        func `a commit that is not on main is refused before anything is built`() async throws {
            let world = Self.world { $0.holding = [:] }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine, .at(Self.named)) }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `a commit that records no package list is refused`() async throws {
            let world = Self.world { $0.pinned = [Self.named: ""] }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine, .at(Self.named)) }
            #expect(world.read(\.events) == ["prepare"])
        }

        @Test
        func `a commit older than the live one is refused, and released as a way back`() async throws {
            let older: @Sendable (inout World.State) -> Void = { $0.holding[Self.named] = [] }
            let refused = Self.world(older)
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(refused.machine, .at(Self.named)) }
            #expect(refused.read(\.events) == ["prepare"])
            let back = Self.world(older)
            #expect(try await Release.Server.example.run(back.machine, .back(Self.named)).commit == Self.named)
        }

        @Test
        func `a named commit is held against the last healthy image where the host names none that runs`() async throws {
            let refused = Self.world {
                $0.running = nil
                $0.holding[Self.named] = []
            }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(refused.machine, .at(Self.named)) }
            #expect(failure?.reason.contains("is older than the live commit \(Self.live)") == true)
        }

        @Test
        func `a live image of unknown commit is replaced by name only as a way back`() async throws {
            let refused = Self.world { $0.noted = [:] }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(refused.machine, .at(Self.named)) }
            #expect(refused.read(\.events) == ["prepare"])
            let back = Self.world { $0.noted = [:] }
            #expect(try await Release.Server.example.run(back.machine, .back(Self.named)).commit == Self.named)
        }
    }
#endif
