#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.deployments Tests` {
        let c1 = World.short("c1")

        @Test
        func `a deployment that never ends is given up after a fixed number of looks`() async throws {
            let world = World { $0.states = [.working] }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine) }
            let state = "still deploying after \(Release.Server.Waits.deployment) looks"
            #expect(failure == .undeployed(deployment: "d1", state: state, image: World.image(c1), previous: World.image("dd")))
            #expect(Cardinal(UInt(world.read(\.pauses).count)) == Release.Server.Waits.deployment)
        }

        @Test
        func `an unhealthy first release stays deployed, and main records its pins`() async throws {
            let world = World {
                $0.healthy = []
                $0.running = nil
                $0.health = [503]
            }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine) }
            #expect(failure?.reason.hasSuffix("no other healthy image is known, so \(World.image(c1)) stays deployed, and main records its pins") == true)
            #expect(world.read(\.records) == [World.id("c1")])
            #expect(world.read(\.handovers).count == 1)
        }

        @Test
        func `a host that says nothing twice is quoted so`() async throws {
            let world = World {
                $0.starts = [false]
                $0.silent = true
            }
            await #expect(throws: Release.Server.Failure.unstarted(commit: World.id("b2"), said: "(nothing)\n--- the second handover:\n(nothing)")) {
                try await Release.Server.example.run(world.machine)
            }
        }

        @Test
        func `why no answer came is part of the failure, for the health address and for a request`() async throws {
            let refused = Release.Server.Answer(status: nil, failure: "connection refused")
            let unhealthy = World { $0.live = ["https://product.example/health": refused] }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(unhealthy.machine) }
            #expect(failure?.reason.contains("https://product.example/health answers 000 (connection refused), not 200") == true)

            let deaf = World { $0.live = ["https://product.example/coordination/mcp": refused] }
            let unanswered = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.probed.run(deaf.machine) }
            #expect(unanswered?.reason.contains("answers 000, not 401, after \(Release.Server.Waits.answers) asks: connection refused\n") == true)
        }

        @Test
        func `an answer without a body ends the line, and a request that makes no address is named`() async throws {
            let world = World { $0.live = ["https://product.example/coordination/mcp": .init(status: .serviceUnavailable)] }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.probed.run(world.machine) }
            #expect(failure?.reason.contains("after \(Release.Server.Waits.answers) asks\n") == true)

            let server = Release.Server.Check.Request(path: try .init("unrooted"))
            let origin = try Release.Server.example
            let at = Release.Server(
                product: origin.product,
                repository: origin.repository,
                image: origin.image,
                health: World.uri("https://product.example:80/health"),
                toolchain: origin.toolchain,
                platform: origin.platform,
                database: origin.database,
                live: [server]
            )
            let unnamed = await #expect(throws: Release.Server.Failure.self) { try await at.run(World().machine) }
            #expect(unnamed?.reason.contains("GET unrooted under https://product.example:80/health is no address") == true)
        }
    }
#endif
