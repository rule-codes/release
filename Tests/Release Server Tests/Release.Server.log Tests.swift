#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.log Tests` {
        static func said(_ world: World) -> String {
            world.logged.replacing(/0{38,}/, with: "").replacing("ghcr.io/owner/product@sha256:", with: "image ")
        }

        @Test
        func `a healthy release says each step`() async throws {
            let world = World()
            _ = try await Release.Server.example.run(world.machine)
            #expect(
                Self.said(world) == """
                    time: the fetch took 0 s
                    release c1 with the pins of the last release, not resolved again (running: image dd)
                    time: the update took 0 s
                    time: the Linux build took 0 s
                    time: the image took 0 s
                    WARNING, migrations: it is not known whether this commit holds one that the running server has not run. Going back to the image before it does not undo a migration. Why it is not known: the server names no check
                    image image c1
                    time: the push took 0 s
                    the host started deployment d1 of image c1
                    time: the deployment took 0 s
                    https://product.example/health answers 200
                    time: the health check took 0 s
                    main records c100000, the pins of what the host runs now
                    time: the release took 0 s
                    released c1 as image c1; before it: image dd
                    """
            )
        }

        @Test
        func `a release whose image before is put back says each step`() async throws {
            let world = World { $0.health = Array(repeating: 503, count: 20) + [200] }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine) }
            #expect(
                Self.said(world) == """
                    time: the fetch took 0 s
                    release c1 with the pins of the last release, not resolved again (running: image dd)
                    time: the update took 0 s
                    time: the Linux build took 0 s
                    time: the image took 0 s
                    WARNING, migrations: it is not known whether this commit holds one that the running server has not run. Going back to the image before it does not undo a migration. Why it is not known: the server names no check
                    image image c1
                    time: the push took 0 s
                    the host started deployment d1 of image c1
                    time: the deployment took 0 s
                    https://product.example/health answers 503, not 200, after 20 asks
                    putting back image dd, which ran before; the database is not restored
                    the host started deployment d2 of image dd
                    https://product.example/health answers 200
                    """
            )
        }

        @Test
        func `a named release of an image that is kept says each step`() async throws {
            let named = World.id("c5")
            let world = World {
                $0.holding = [World.id("e1"): [named]]
                $0.kept = OCI.Distribution.Reference(rawValue: "ghcr.io/owner/product:c5")
            }
            _ = try await Release.Server.example.run(world.machine, .back(named))
            #expect(
                Self.said(world) == """
                    time: the fetch took 0 s
                    release c5, as named, with the package list it records (running: image dd)
                    time: the update took 0 s
                    ghcr.io/owner/product:c5 was built from this commit c500000; it is not built again
                    WARNING, migrations: it is not known whether this commit holds one that the running server has not run. Going back to the image before it does not undo a migration. Why it is not known: the server names no check
                    image image c5
                    time: the push took 0 s
                    the host started deployment d1 of image c5
                    time: the deployment took 0 s
                    https://product.example/health answers 200
                    time: the health check took 0 s
                    main holds c500000 already; there is nothing to record
                    time: the release took 0 s
                    released c5 as image c5; before it: image dd
                    """
            )
        }

        @Test
        func `a founder release that ends an older one and runs a required test says each step`() async throws {
            let world = World { $0.others = [.init(number: 1, process: .init(4242))] }
            _ = try await Release.Server.example.with(required: ["Page Tests"], check: .example).run(world.machine, .founder(newest: []))
            #expect(world.read(\.events).filter { $0.hasPrefix("remove") }.count == 4)
            #expect(
                Self.said(world) == """
                    an older release of this product runs (process 4242)
                    ended release 1, which was still resolving, building or checking
                    founder mode, which only Coen orders. Skipped: the update of this command, the wait for an older release that is not deploying yet, the look at the servers this one depends on and the image's check
                    time: the fetch took 0 s
                    release c1 with the pins of the last release, not resolved again (running: image dd)
                    time: the update took 0 s
                    time: the Linux build took 0 s
                    time: the image took 0 s
                    required test Page Tests passed
                    time: the required tests took 0 s
                    WARNING, migrations: it is not known whether this commit holds one that the running server has not run. Going back to the image before it does not undo a migration. Why it is not known: the new image's database names no migration
                    time: the look for new migrations took 0 s
                    image image c1
                    time: the push took 0 s
                    the host started deployment d1 of image c1
                    time: the deployment took 0 s
                    https://product.example/health answers 200
                    time: the health check took 0 s
                    main records c100000, the pins of what the host runs now
                    time: the release took 0 s
                    released c1 as image c1; before it: image dd
                    """
            )
        }

        @Test
        func `a rollback that ends a release says each step`() async throws {
            let world = World {
                $0.healthy = [World.image("cc")]
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.stuck = true
            }
            _ = try await Release.Server.example.rollback(world.machine)
            #expect(world.read(\.signalled) == [false])
            #expect(world.read(\.given) == [2])
            #expect(
                Self.said(world) == """
                    ended release 1 for this rollback
                    rolling back to image cc (running: image dd); the database is not restored
                    the host started deployment d1 of image cc
                    https://product.example/health answers 200
                    rolled back to image cc; before it: image dd
                    """
            )
        }

        @Test
        func `an update whose main moved with its manifest says each step`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.manifests = [World.id("e3"): "another manifest"]
                $0.commits = ["c1", "c2"]
            }
            _ = try await Release.Server.example.update(world.machine)
            #expect(
                Self.said(world) == """
                    updating every package to its latest:

                    WARNING: the server names no check, so no database runs beside its tests, and a test that needs one is skipped
                    main moved to e300000; c200000 merges c100000 into it
                    WARNING: the server names no check, so no database runs beside its tests, and a test that needs one is skipped
                    Package.swift changed on the newer main, so the tests ran again, on c200000, and pass
                    main records c200000, every package at its latest, built and tested; nothing was deployed
                    the tested commit and its package list are on main. To release exactly these, give the order: at c1
                    """
            )
        }

        @Test
        func `an update whose main moved with its pins, twice says each step`() async throws {
            let pins = World.resolved(["json": "a9"])
            let world = World {
                $0.recording = [.moved(World.id("e3")), .moved(World.id("e4")), .recorded]
                $0.pinned = [World.id("e3"): pins, World.id("e4"): pins]
                $0.commits = ["c1", "c2", "c3"]
            }
            _ = try await Release.Server.example.update(world.machine)
            #expect(
                Self.said(world) == """
                    updating every package to its latest:

                    WARNING: the server names no check, so no database runs beside its tests, and a test that needs one is skipped
                    main's own pins changed in e300000, so these do not replace them
                    main moved to e300000 since the fetch: the pins commit c100000 is not on main, and the next release starts from the pins main holds
                    main moved to e400000; merging c100000 again
                    main holds the tested commit in its history and keeps its own package list
                    the tested commit and its package list are on main. To release exactly these, give the order: at c1
                    """
            )
        }

        @Test
        func `an update that moves nothing says each step`() async throws {
            let world = World { $0.committed = "e1" }
            _ = try await Release.Server.example.update(world.machine)
            #expect(
                Self.said(world) == """
                    every package is already at its latest; there is nothing to record. To release this commit and no newer one, give the order: at e1
                    """
            )
        }

        @Test
        func `a commit that does not build on the newer main is said not to be merged`() async throws {
            let world = World {
                $0.recording = [.moved(World.id("e3")), .recorded]
                $0.commits = ["c1", "c2", "c3"]
                $0.unbuilts = [nil, "error: no member"]
            }
            _ = try await Release.Server.example.update(world.machine)
            #expect(Self.said(world).contains("c100000 could not be merged into the newer main:\nerror: no member"))
        }

        @Test
        func `the wait for an older release is said once`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.stuck = true
            }
            await #expect(throws: Release.Server.Failure.self) { try await Release.Server.example.run(world.machine, .founder(newest: [])) }
            #expect(world.read(\.log).filter { $0.hasPrefix("an older release") }.count == 1)
        }
    }
#endif
