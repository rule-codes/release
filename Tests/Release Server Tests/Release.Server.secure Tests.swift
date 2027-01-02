#if Server
    import Testing
    import Time
    @testable import Release_Server

    @Suite
    struct `Release.Server.secure Tests` {
        static let first: Release.Server.Migration = .init("app.migrations: Version 1")

        static let second: Release.Server.Migration = .init("app.migrations: Version 2")

        static let both = [[Self.first.name], [Self.first.name, Self.second.name]]

        static var server: Release.Server {
            get throws {
                let example = try Release.Server.example
                return Release.Server(
                    product: example.product,
                    repository: example.repository,
                    image: example.image,
                    health: example.health,
                    toolchain: example.toolchain,
                    platform: example.platform,
                    database: .init(addon: "product-db", schemas: [.init("app"), .init("mail")], backup: "backup", variable: try .init("DATABASE_URL"))
                )
            }
        }

        static func refusal(_ world: World, _ mode: Release.Server.Mode = .normal, migrating: [Release.Server.Migration] = []) async throws -> Release.Server.Failure? {
            let server = try Self.server
            return await #expect(throws: Release.Server.Failure.self) { try await server.run(world.machine, mode, migrating: migrating) }
        }

        @Test(arguments: [Release.Server.Mode.normal, .founder(newest: [])])
        func `a release makes a backup and proves it with its own image before it pushes`(_ mode: Release.Server.Mode) async throws {
            let world = World { $0.migrations = Self.both }
            _ = try await Self.server.run(world.machine, mode, migrating: [Self.second])
            let events = world.read(\.events)
            let copying = ["address", "dump app,mail", "restore"]
            #expect(events.filter { copying.contains($0) } == copying)
            #expect(events.filter { !copying.contains($0) } == ["prepare", "commit", "build", "image", "migrate", "drop", "proof", "push", "hold", "deploy", "record"])
            #expect(try #require(events.firstIndex(of: "restore")) < #require(events.firstIndex(of: "migrate")))
            let ran = try #require(world.read(\.ran).first)
            #expect(ran.environment == [try .init("DATABASE_URL"): "postgres://swift@host.docker.internal:5432/scratch"])
            #expect(ran.reach == .machine)
            #expect(world.read(\.proofs) == [.init(backup: World.backup, commit: World.id("c1"), made: .init(secondsSinceUnixEpoch: 0), migrations: [Self.second])])
        }

        @Test
        func `the migrations are exactly those the order names, and the refusal gives the words to order them`() async throws {
            let unnamed = World { $0.migrations = Self.both }
            #expect(
                try await Self.refusal(unnamed)
                    == .unexpected(
                        """
                        the order does not name 1 that the release would run: app.migrations: Version 2
                        To release with exactly these, end the order with: migrating 'app.migrations: Version 2'
                        """
                    )
            )
            #expect(unnamed.read(\.events).last == "proof")

            let idle = World { $0.migrations = [[Self.first.name], [Self.first.name]] }
            #expect(
                try await Self.refusal(idle, migrating: [Self.second])
                    == .unexpected("the order names 1 that the release would not run: app.migrations: Version 2\nThe release runs none, so its order names none.")
            )
            #expect(idle.read(\.handovers).isEmpty)
            #expect(Release.Server.Migration.quoted([.init("a: it's")]) == #"'a: it'\''s'"#)
        }

        @Test
        func `a change of the tables that no migration records must be named too`() async throws {
            let change = { (state: inout World.State) in
                state.migrations = [[Self.first.name], [Self.first.name]]
                state.shapes = [["app.people.age integer", "app.people.email text"], ["app.people.email text", "app.people.name text"]]
            }
            let added: Release.Server.Migration = .init("unrecorded, added: app.people.name text")
            let removed: Release.Server.Migration = .init("unrecorded, removed: app.people.age integer")
            #expect(try await Self.refusal(World(change))?.reason.contains("does not name 2 that the release would run: \(added.name); \(removed.name)") == true)
            let named = World(change)
            _ = try await Self.server.run(named.machine, migrating: [removed, added])
            #expect(named.read(\.handovers).count == 1)
        }

        @Test
        func `the file beside the release package names migrations too, and the release says where each name came from`() async throws {
            let third: Release.Server.Migration = .init("app.migrations: Version 3")
            let world = World {
                $0.migrations = [[Self.first.name], [Self.first.name, Self.second.name, third.name]]
                $0.named = [World.id("c1"): "\(Self.second.name)\r\n\n  \(Self.first.name)  \n"]
            }
            _ = try await Self.server.run(world.machine, migrating: [third])
            #expect(world.read(\.log).contains("migration app.migrations: Version 2: named by release/Migrating.txt"))
            #expect(world.read(\.log).contains("migration app.migrations: Version 3: named by the order"))
            #expect(world.read(\.handovers).count == 1)

            let both = World {
                $0.migrations = Self.both
                $0.named = [World.id("c1"): Self.second.name]
            }
            _ = try await Self.server.run(both.machine, migrating: [Self.second])
            #expect(both.read(\.log).contains("migration app.migrations: Version 2: named by the order and release/Migrating.txt"))
        }

        @Test
        func `a migration that neither the order nor the file names is refused, and the order still names no other`() async throws {
            let unnamed = World {
                $0.migrations = Self.both
                $0.named = [World.id("c1"): Self.first.name]
            }
            #expect(
                try await Self.refusal(unnamed)
                    == .unexpected(
                        """
                        neither the order nor release/Migrating.txt names 1 that the release would run: app.migrations: Version 2
                        To release with exactly these, end the order with: migrating 'app.migrations: Version 2'
                        """
                    )
            )
            #expect(unnamed.read(\.handovers).isEmpty)

            let idle = World {
                $0.migrations = [[Self.first.name], [Self.first.name]]
                $0.named = [World.id("c1"): Self.first.name]
            }
            #expect(try await Self.refusal(idle, migrating: [Self.second])?.reason.contains("the order names 1 that the release would not run") == true)
        }

        @Test
        func `the backup of a release that runs a migration is held before the image is handed over`() async throws {
            let migrating = World { $0.migrations = Self.both }
            _ = try await Self.server.run(migrating.machine, migrating: [Self.second])
            #expect(
                migrating.read(\.log).contains(
                    "kept /backup/product-0.dump: it is held for at least 30 days, as made before a release that ran migrations: app.migrations: Version 2"
                )
            )

            let idle = World { $0.migrations = [[Self.first.name], [Self.first.name]] }
            _ = try await Self.server.run(idle.machine)
            #expect(!idle.read(\.events).contains("hold"))

            let dry = World { $0.migrations = Self.both }
            _ = try await Self.refusal(dry, .dry, migrating: [Self.second])
            #expect(!dry.read(\.events).contains("hold"))

            let failing = World {
                $0.migrations = Self.both
                $0.failing = ["hold": "disk full"]
            }
            #expect(try await Self.refusal(failing, migrating: [Self.second]) == .unsaved("/backup/product-0.dump could not be marked to be kept:\ndisk full"))
            #expect(failing.read(\.handovers).isEmpty)
        }

        @Test
        func `a backup says which backups are kept, and why`() throws {
            let world = World { $0.retained = [.init(backup: World.backup, newest: true, migrations: [Self.second])] }
            _ = try Self.server.backup(world.machine)
            #expect(
                world.read(\.log).last
                    == "kept /backup/product-0.dump: it is one of the newest 7, and it is held for at least 30 days, as made before a release that ran migrations: app.migrations: Version 2"
            )
        }

        @Test(arguments: ["address", "dump app,mail"])
        func `a backup that is not made stops the release`(_ step: String) async throws {
            let world = World { $0.failing = [step: "refused"] }
            #expect(try await Self.refusal(world) == .unsaved("refused"))
            #expect(world.read(\.events).contains(step))
            #expect(!world.read(\.events).contains { ["restore", "migrate", "push"].contains($0) })
        }

        @Test
        func `a build that fails, or a release that is ended during it, removes the copy of the data`() async throws {
            let broken = World { $0.unbuilt = "error: no member" }
            guard case .unbuilt = try await Self.refusal(broken) else {
                Issue.record("a failed build was released")
                return
            }
            let ended = World { $0.ending = "image" }
            #expect(try await Self.refusal(ended) == Self.ended)
            for world in [broken, ended] {
                #expect(world.read(\.events).filter { ["restore", "drop"].contains($0) } == ["restore", "drop"])
                #expect(!world.read(\.events).contains { ["migrate", "push"].contains($0) })
            }
        }

        @Test
        func `a backup that became too old during the build is made again`() async throws {
            let world = World {
                $0.migrations = [[Self.first.name], [Self.first.name]]
                $0.clock = [5_401, 0]
            }
            _ = try await Self.server.run(world.machine)
            let steps = ["dump app,mail", "restore", "migrate", "drop"]
            #expect(world.read(\.events).filter { steps.contains($0) } == ["dump app,mail", "restore", "drop", "dump app,mail", "restore", "migrate", "drop"])
            #expect(world.logged.contains("became too old during the build, so a new backup is made"))
            #expect(world.read(\.handovers).count == 1)
        }

        @Test(arguments: ["restore", "migrate", "drop", "proof"])
        func `a step of the proof that fails stops the release, and no step but the removal of the copy follows it`(_ step: String) async throws {
            let world = World {
                $0.failing = [step: "error: no\nDETAIL:  Key (email)=(a@b.example) exists."]
                $0.migrations = Self.both
            }
            let failure = try await Self.refusal(world, migrating: [Self.second])
            guard case .unrestored = failure else {
                Issue.record("\(failure.map(\.reason) ?? "released")")
                return
            }
            if step == "restore" {
                #expect(!world.read(\.events).contains { ["migrate", "drop", "push"].contains($0) })
            } else {
                #expect(world.read(\.events).last == (step == "migrate" ? "drop" : step))
            }
            if step == "migrate" { #expect(failure?.reason.contains("a@b.example") == false) }
            #expect(world.read(\.proofs).isEmpty)
        }

        @Test
        func `a copy that could not be removed after a failed migration is named`() async throws {
            let world = World { $0.failing = ["migrate": "no", "drop": "busy"] }
            _ = try await Self.refusal(world)
            #expect(world.logged.contains("the scratch database scratch was not dropped, and holds a copy of the data:\nbusy"))
        }

        @Test
        func `a database in which no migration is recorded is not proved`() async throws {
            let failure = try await Self.refusal(World())
            #expect(failure?.reason.contains("no migration is recorded in the restored database") == true)
        }

        @Test
        func `a backup older than 90 minutes at the deploy stops it, and one of 90 minutes does not`() async throws {
            let old = World {
                $0.migrations = [[Self.first.name], [Self.first.name]]
                $0.clock = [0, 60, 60, 5_401]
            }
            #expect(try await Self.refusal(old) == .outdated("/backup/product-0.dump was made 90 minutes ago"))
            #expect(old.read(\.events).last == "push")
            #expect(old.read(\.handovers).isEmpty)

            let fresh = World {
                $0.migrations = [[Self.first.name], [Self.first.name]]
                $0.clock = [5_400]
            }
            _ = try await Self.server.run(fresh.machine)
            #expect(fresh.read(\.handovers).count == 1)
        }

        @Test
        func `a dry run says what would be refused, and what would not`() async throws {
            let refused = World { $0.migrations = Self.both }
            guard case .stopped(let said) = try await Self.refusal(refused, .dry) else {
                Issue.record("the dry run did not end before the push")
                return
            }
            #expect(said.contains("A release of it would be refused: the migrations are not those named for the release"))
            #expect(!refused.read(\.events).contains("push"))

            let passed = World { $0.migrations = Self.both }
            let failure = try await Self.refusal(passed, .dry, migrating: [Self.second])
            #expect(failure?.reason.contains("refused") == false)
            #expect(passed.read(\.proofs).count == 1)
        }

        @Test
        func `the order backup makes a backup alone, and needs a database`() throws {
            let world = World()
            #expect(try Self.server.backup(world.machine) == World.backup)
            #expect(world.read(\.events) == ["address", "dump app,mail"])
            #expect(throws: Release.Server.Failure.unsaved("the release of product states that it has no database")) {
                try Release.Server.example.backup(world.machine)
            }
        }

        @Test
        func `the order restore proves the newest backup with the commit it is given, and deploys nothing`() async throws {
            let commit = World.id("a7")
            let world = World {
                $0.holding = [World.id("e1"): [commit]]
                $0.pinned = [commit: World.resolved(["json": "a1"])]
                $0.migrations = Self.both
            }
            let proof = try await Self.server.restore(world.machine, commit)
            #expect(proof.commit == commit)
            #expect(proof.migrations == [Self.second])
            #expect(world.read(\.events) == ["prepare", "checkout a700000", "build", "image", "restore", "migrate", "drop", "proof"])
            #expect(world.read(\.given) == [2])

            let empty = World { $0.newest = nil }
            await #expect(throws: Release.Server.Failure.unrestored("there is no backup in backup; the order backup makes one")) {
                try await Self.server.restore(empty.machine)
            }
        }

        @Test
        func `a server without a database makes no backup, and its order names no migration`() async throws {
            let world = World()
            _ = try await Release.Server.example.run(world.machine)
            #expect(!world.read(\.events).contains("address"))
            await #expect(throws: Release.Server.Failure.unexpected("the release of product states that it has no database, so it runs none")) {
                try await Release.Server.example.run(World().machine, migrating: [Self.first])
            }
            #expect(throws: Release.Server.Cause("this machine keeps no backups")) { try Release.Server.Vault.none.newest() }
        }

        static let ended = Release.Server.Failure.replaced("a rollback or a founder release that was started after it")

        @Test
        func `a release ended during the proof pushes nothing`() async throws {
            let world = World {
                $0.ending = "proof"
                $0.migrations = Self.both
            }
            #expect(try await Self.refusal(world, migrating: [Self.second]) == Self.ended)
            #expect(world.read(\.events).last == "proof")
        }

        @Test
        func `the backup and the migrations its restore ran are named in the log`() async throws {
            let world = World { $0.migrations = Self.both }
            _ = try await Self.server.restore(world.machine)
            let proved = "the restore of /backup/product-0.dump is proved; migrations that \(World.short("c1")) runs on it: "
            #expect(world.read(\.log).last == proved + "app.migrations: Version 2")
            let none = World { $0.migrations = [[Self.first.name], [Self.first.name]] }
            _ = try await Self.server.restore(none.machine)
            #expect(none.read(\.log).last == proved + "none")
            _ = try Self.server.backup(none.machine)
            #expect(none.read(\.log).last == "backup /backup/product-0.dump")
        }

        @Test
        func `the order restore waits for an older release, and says what it changed in the clone`() async throws {
            let world = World {
                $0.others = [.init(number: 1, process: .init(4242))]
                $0.leaves = true
                $0.discarded = ["Package.swift"]
                $0.healthy = []
                $0.migrations = Self.both
            }
            _ = try await Self.server.restore(world.machine)
            #expect(world.read(\.pauses) == [Release.Server.Waits.turn])
            #expect(world.read(\.log).contains("discarded a local change in the clone: Package.swift"))
        }

        @Test
        func `the order restore ends at the step that fails, before it touches a copy`() async throws {
            let server = try Self.server
            func failure(_ commit: Git.Object.ID? = nil, _ change: (inout World.State) -> Void) async -> (failure: Release.Server.Failure?, last: String?) {
                let world = World(change)
                let failure = await #expect(throws: Release.Server.Failure.self) { try await server.restore(world.machine, commit) }
                return (failure, world.read(\.events).last)
            }
            #expect(await failure { $0.failing = ["prepare": "no network"] } == (.unfetched("no network"), "prepare"))
            #expect(await failure { $0.failing = ["newest": "the list is unreadable"] } == (.unrestored("the list is unreadable"), "image"))
            #expect(await failure { $0.ending = "image" } == (Self.ended, "image"))
            let unknown = await failure(World.id("a7")) { _ in }
            guard case .unreleasable = unknown.failure else {
                Issue.record("a commit that main does not hold was taken")
                return
            }
            #expect(unknown.last == "prepare")
            let stopped = await failure {
                $0.ending = "restore"
                $0.failing = ["restore": "cut short"]
            }
            #expect(stopped == (Self.ended, "restore"))
        }
    }
#endif
