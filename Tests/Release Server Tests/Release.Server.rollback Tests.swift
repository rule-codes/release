#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.rollback Tests` {
        @Test
        func `a rollback whose image does not answer fails, and marks nothing`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.health = [503]
            }
            let failure = await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.rollback(world.machine) }
            #expect(failure?.reason.hasSuffix("answers 503, not 200, after \(Release.Server.Waits.health) asks") == true)
            #expect(world.read(\.settled).isEmpty)
        }

        @Test
        func `a rollback whose deployment the host stops fails, and marks nothing`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.states = [.failed("FAIL")]
            }
            await #expect(throws: Release.Server.Failure.undeployed(deployment: "d1", state: "FAIL", image: World.image("cc"), previous: World.image("dd"))) {
                try await Release.Server.example.rollback(world.machine)
            }
            #expect(world.read(\.settled).isEmpty)
        }

        @Test
        func `a rollback stands when its image cannot be marked, and says so`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.failing = ["settle": "no such image"]
            }
            #expect(try await Release.Server.example.rollback(world.machine) == World.image("cc"))
            #expect(world.logged.contains("the image could not be marked as the healthy one:\nno such image"))
        }

        @Test
        func `a rollback waits for a release that began to hand over at that moment, and passes over one that is ended`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.others = [.init(number: 1, process: .init(4242)), .init(number: 3, process: .init(4243), phase: .stopped)]
                $0.refusing = ["1 building stopped"]
            }
            _ = try await Release.Server.example.rollback(world.machine)
            #expect(world.read(\.pauses).first == Release.Server.Waits.turn)
            #expect(world.read(\.moves).filter { $0 == "1 building stopped" }.count == 2)
            #expect(!world.read(\.moves).contains { $0.hasPrefix("3") })
        }
    }
#endif
