#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Test Tests` {
        @Test
        func `a required test that fails stops the release before the push and is named`() async throws {
            let world = World { $0.unproven = "Legal Tests" }
            let server = try Release.Server.example.with(required: ["Page Tests", "Legal Tests", "Later Tests"])
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(failure?.step == "a required test did not pass, so nothing was pushed: Legal Tests")
            #expect(failure?.reason.hasSuffix("error: the page lacks the words") == true)
            let events = world.read(\.events)
            #expect(events.filter { $0.hasPrefix("require") } == ["require Page Tests", "require Legal Tests"])
            #expect(!events.contains("push"))
            #expect(!events.contains("deploy"))
            #expect(world.read(\.records).isEmpty)
        }

        @Test
        func `required tests that pass run on the commit released, after its build and before the push`() async throws {
            let world = World()
            _ = try await Release.Server.example.with(required: ["Legal Tests"]).run(world.machine)
            let events = world.read(\.events)
            let order = ["resolve coordination", "commit", "build", "require Legal Tests", "push"].compactMap { events.firstIndex(of: $0) }
            #expect(order.count == 5)
            #expect(order == order.sorted())
        }

        @Test
        func `an image kept from before is pushed only after the required tests pass`() async throws {
            let world = World {
                $0.kept = World.image("aa")
                $0.unproven = "Legal Tests"
            }
            let server = try Release.Server.example.with(required: ["Legal Tests"])
            await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `founder mode runs the required tests too`() async throws {
            let world = World { $0.unproven = "Legal Tests" }
            let server = try Release.Server.example.with(required: ["Legal Tests"])
            await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine, .founder(newest: [])) }
            #expect(!world.read(\.events).contains("push"))
        }

        @Test
        func `required tests run beside the throwaway database, which is removed`() async throws {
            let world = World { $0.unproven = "Legal Tests" }
            let server = try Release.Server.example.with(required: ["Legal Tests"], check: .example)
            await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine) }
            #expect(world.read(\.tested).first?.keys.map { "\($0)" }.sorted() == ["POSTGRES_DB", "POSTGRES_HOST", "POSTGRES_PORT", "POSTGRES_USER"])
            #expect(world.read(\.events).last?.hasPrefix("remove") == true)
        }

        @Test
        func `required tests do not run beside a database that publishes no port`() async throws {
            let bench = Bench { $0.published = false }
            let world = World()
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(required: ["Legal Tests"], check: .example).run(bench.machine(world))
            }
            #expect(failure == .unproven([.init("Legal Tests")], "the throwaway database publishes no port"))
            #expect(world.read(\.tested).isEmpty)
        }
    }

    extension Release.Server {
        func with(required: [Swift.String], check: Check? = nil) -> Self {
            Self(
                product: product,
                repository: repository,
                image: image,
                health: health,
                toolchain: toolchain,
                platform: platform,
                database: database,
                check: check,
                own: ["coordination"],
                required: required.map { Test($0) }
            )
        }
    }
#endif
