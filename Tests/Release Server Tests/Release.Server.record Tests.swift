#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.record Tests` {
        @Test
        func `main refusing the pins is logged, and the release stands`() async throws {
            let world = World { $0.record = .refused(.init("remote: protected branch")) }
            #expect(try await Release.Server.example.run(world.machine).pins == .unrecorded)
            #expect(world.logged.contains("main refused the pins commit \(World.short("c1")):\nremote: protected branch"))
        }

        @Test
        func `an update whose tests fail on the newer main's manifest does not put its pins there`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .refused(.init("remote: protected branch"))]
                $0.manifests = [World.id("e3"): "another manifest"]
                $0.untesteds = [nil, "error: a law broke"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .unrecorded)
            #expect(world.logged.contains("the tests do not pass on \(World.short("c1")):\nthe server's tests failed; no pins were recorded:\nerror: a law broke"))
            #expect(world.logged.contains("main refused the merge of \(World.short("c1")):\nremote: protected branch"))
        }

        @Test
        func `an update whose commit reached main another way is recorded without a merge`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3"))]
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
                $0.holding = [World.id("e3"): [World.id("c1")]]
            }
            #expect(try await Release.Server.example.update(world.machine) == .recorded)
            #expect(world.read(\.records) == [World.id("c1")])
        }

        @Test
        func `a tested commit that cannot be merged into main is not recorded, and the log says why`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3"))]
                $0.pinned = [World.id("e3"): World.resolved(["json": "a9"])]
                $0.failing = ["join \(World.short("c1")) to \(World.short("e3"))": "fatal: refusing to merge"]
            }
            #expect(try await Release.Server.example.update(world.machine) == .unrecorded)
            #expect(world.logged.contains("\(World.short("c1")) could not be kept on main:\nfatal: refusing to merge"))
        }

        @Test
        func `a clone's lines are logged by an update too`() async throws {
            let world = World { $0.discarded = ["Sources/Edited.swift"] }
            _ = try await Release.Server.example.update(world.machine)
            #expect(world.logged.contains("discarded a local change in the clone: Sources/Edited.swift"))
        }

        @Test(arguments: [("https://github.com/owner/product", "owner/product"), ("https://github.com/owner/product.git/", "owner/product"), ("https://github.com/product", nil)])
        func `a replay is posted for a repository of an owner and a name`(_ address: String, _ name: String?) throws {
            let example = try Release.Server.example
            let server = Release.Server(
                product: example.product,
                repository: World.uri(address),
                image: example.image,
                health: example.health,
                toolchain: example.toolchain,
                platform: example.platform,
                database: example.database
            )
            #expect(server.subject(.init(id: World.id("c1"))).map { "\($0.repository)" } == name)
        }

        @Test
        func `required tests that cannot begin are all named`() async throws {
            let world = World { $0.failing = ["start check-product-database": "no such image"] }
            let failure = await #expect(throws: Release.Server.Failure.self) {
                try await Release.Server.example.with(required: ["Page Tests", "Legal Tests"], check: .example).run(world.machine)
            }
            #expect(failure == .unproven(["Page Tests", "Legal Tests"].map { .init($0) }, "the database server did not start:\nno such image"))
        }
    }
#endif
