#if Command
    import File_System
    import File_System_Interface
    import ISO_9075_2
    import Process
    import Synchronization
    import Release_Test_Support
    import Testing
    import Time
    @testable import Release_Command
    @testable import Release_Server

    @Suite(.enabled(if: Stage.host != nil, "needs a PostgreSQL, named by POSTGRES_HOST"))
    struct `Release.Server.Vault Tests` {
        static let second: Release.Server.Migration = .init("app.migrations: Version 2")

        static let migration = "INSERT INTO app.migrations VALUES ('Version 2'); ALTER TABLE app.people ADD COLUMN name text"

        let stage: Stage

        init() throws { stage = try Stage() }

        func refusal(migrating: [Release.Server.Migration] = [], at address: Swift.String? = nil, _ mode: Release.Server.Mode = .normal) async throws -> Swift.String {
            let server = try stage.server
            let machine = try stage.machine(at: address)
            let failure = await #expect(throws: Release.Server.Failure.self) { try await server.run(machine, mode, migrating: migrating) }
            #expect(try stage.scratches().isEmpty)
            #expect(!stage.state.withLock { $0.steps.contains("deploy") })
            return failure?.reason ?? ""
        }

        @Test
        func `a release dumps the live schemas, restores and migrates the copy, and only then deploys`() async throws {
            stage.state.withLock { $0.statements = [Self.migration] }
            _ = try await stage.server.run(stage.machine(), migrating: [Self.second])
            #expect(stage.state.withLock { $0.steps } == ["migrate", "push", "deploy"])
            let dump = try #require(stage.dumps().first { $0.hasSuffix(".dump") })
            #expect(stage.dumps() == ["made", dump, dump + ".migrated", dump + ".proof"])
            #expect(stage.mode(stage.folder) == "700")
            for name in stage.dumps() { #expect(stage.mode(try stage.tools.path("backup/\(name)")) == "600") }
            let proof = try #require(try stage.tools.text("backup/\(dump).proof")).split(separator: "\n")
            #expect(proof.count == 4)
            #expect(proof.prefix(2) == ["dump \(dump)", "commit \(Stage.commit)"])
            #expect(proof.last == "migration app.migrations: Version 2")
            #expect(try stage.sql("SELECT count(*) FROM app.migrations", in: stage.live) == "1")
            #expect(try stage.scratches().isEmpty)
        }

        @Test
        func `the copy holds the schemas that are named and no other`() throws {
            let vault = try stage.vault
            let schemas = try #require(try stage.server.database).schemas
            let backup = try vault.dump(schemas, at: .init(stage.address))
            let scratch = try vault.restore(backup, schemas: schemas)
            let tables = "SELECT string_agg(schemaname || '.' || tablename, ' ' ORDER BY 1) FROM pg_tables WHERE schemaname IN ('app', 'other', 'public')"
            #expect(try stage.sql(tables, in: scratch.name.name).split(separator: " ").sorted() == ["app.migrations", "app.people", "public.pages"])
            #expect(try stage.sql("SELECT count(*) FROM app.people", in: scratch.name.name) == "2")
            #expect(try vault.newest() == backup)

            stage.state.withLock { $0.later += .seconds(2) }
            let next = try vault.restore(backup, schemas: schemas)
            #expect(try stage.scratches() == next.name.name)
            try vault.drop(next)
        }

        @Test
        func `a database that holds nothing yet has a backup of nothing, and a wrong name is refused where it holds something`() throws {
            let vault = try stage.vault
            let schemas = [ISO.`9075`.`2`.Identifier("customer first")]
            #expect(throws: Release.Server.Cause.self) { try vault.dump(schemas, at: .init(stage.address)) }

            try stage.sql("DROP SCHEMA app, other, public CASCADE; CREATE SCHEMA public", in: stage.live)
            stage.state.withLock { $0.later += .seconds(2) }
            let backup = try vault.dump(schemas, at: .init(stage.address))
            let scratch = try vault.restore(backup, schemas: schemas)
            #expect(try vault.objects(in: scratch).isEmpty)
            try vault.drop(scratch)
        }

        @Test
        func `an old backup is refused at the deploy`() async throws {
            stage.state.withLock { $0.pushing = .seconds(91 * 60) }
            #expect(try await refusal().hasPrefix("the backup is older than 90 minutes; nothing was deployed:"))
        }

        @Test
        func `a restore that fails is refused, and nothing runs on it`() async throws {
            try stage.sql("CREATE FUNCTION other.short(text) RETURNS text LANGUAGE sql IMMUTABLE AS 'SELECT $1'", in: stage.live)
            try stage.sql("CREATE VIEW app.short AS SELECT other.short(email) FROM app.people; GRANT ALL ON app.short TO \(stage.user)", in: stage.live)
            let reason = try await refusal()
            #expect(reason.hasPrefix("the restore of the backup is not proved; nothing was deployed:\npg_restore failed: exit status 1"))
            #expect(reason.contains("schema \"other\" does not exist"))
            #expect(!stage.state.withLock { $0.steps.contains("migrate") })
            #expect(!stage.dumps().contains { $0.hasSuffix(".proof") })
        }

        @Test
        func `a dump that was cut short is refused`() throws {
            let vault = try stage.vault
            let backup = try vault.dump([.init("app")], at: .init(stage.address))
            #expect(Tools.shell.run(["sh", "-c", "head -c 900 \"$0\" > \"$0.cut\" && mv \"$0.cut\" \"$0\"", backup.file.string]).succeeded)
            #expect(throws: Release.Server.Cause.self) { try vault.restore(backup, schemas: [.init("app")]) }
            #expect(try stage.scratches().isEmpty)
        }

        @Test
        func `a migration that fails is refused, and says no row of the data`() async throws {
            stage.state.withLock {
                $0.statements = ["INSERT INTO app.people SELECT email FROM app.people LIMIT 1", "CREATE UNIQUE INDEX ON app.people (email)"]
            }
            let reason = try await refusal()
            #expect(reason.contains("the migrations of ghcr.io/owner/product:c1c1c1c failed on the restored backup:"))
            #expect(reason.contains("could not create unique index"))
            #expect(!reason.contains("a@b.example"))
            #expect(!stage.dumps().contains { $0.hasSuffix(".proof") })
        }

        @Test
        func `a migration the order does not name is refused, and so is a named one that would not run`() async throws {
            #expect(try await refusal(migrating: [Self.second]).contains("the order names 1 that the release would not run: app.migrations: Version 2"))
            stage.state.withLock {
                $0.statements = [Self.migration]
                $0.later += .seconds(2)
            }
            #expect(try await refusal().contains("end the order with: migrating 'app.migrations: Version 2'"))
            stage.state.withLock { $0.later += .seconds(2) }
            #expect(try await refusal(.dry).contains("A release of it would be refused: the migrations are not those named for the release"))
        }

        @Test
        func `a table changed without a recorded migration is refused`() async throws {
            stage.state.withLock { $0.statements = ["ALTER TABLE app.people ADD COLUMN age int; CREATE INDEX aged ON app.people (age)"] }
            let reason = try await refusal()
            #expect(reason.contains("does not name 2 that the release would run: unrecorded, added: app.aged index; unrecorded, added: app.people.age integer"))
        }

        @Test
        func `the address is in the environment of pg_dump alone, and in no argument, line, error or file`() async throws {
            stage.state.withLock { $0.statements = [Self.migration] }
            _ = try await stage.server.run(stage.machine(), migrating: [Self.second])
            let gone = stage.address.replacing(stage.live, with: "gone_\(stage.word)")
            stage.state.withLock {
                $0.later += .seconds(2)
                $0.steps = []
            }
            let failed = try await refusal(at: gone)
            #expect(failed.contains("pg_dump failed: exit status 1\n(a line that names the database's address is not shown)"))
            #expect(!stage.dumps().contains { $0.hasSuffix(".part") })

            let ran = stage.state.withLock { $0.ran }
            let secret = Swift.Array(Stage.password.utf8)
            let holders = ran.filter { $0.changes["PGPASSWORD"] == .some(.some(secret)) }
            #expect(holders.count == 2)
            #expect(holders.allSatisfy { $0.arguments.contains("pg_dump") })
            var shown = [failed] + stage.state.withLock { $0.log } + ran.flatMap(\.arguments)
            for name in stage.dumps() where !name.hasSuffix(".dump") { shown.append(try #require(try stage.tools.text("backup/\(name)"))) }
            for part in [Stage.password, stage.user, stage.live, "gone_\(stage.word)"] { #expect(!shown.contains { $0.contains(part) }) }
        }

        @Test
        func `the newest seven dumps are kept, with what the command did not make`() throws {
            let vault = try stage.vault
            var made: [Release.Server.Backup] = []
            for index in 0..<9 {
                made.append(try vault.dump([.init("app")], at: .init(stage.address)))
                try vault.record(.init(backup: made[index], commit: .init(Stage.commit), made: stage.now(), migrations: []))
                if index == 0 {
                    for name in ["release-1.dump", "\(stage.word)-5.dump", "note.txt"] { try stage.tools.write("backup/\(name)", "by hand") }
                    try stage.tools.write("backup/made", "7\n" + (try #require(try stage.tools.text("backup/made"))))
                    try stage.tools.write("backup/\(stage.word)-7.dump.part", "cut off")
                }
                stage.state.withLock { $0.later += .seconds(2) }
            }
            let names = made.suffix(7).compactMap { $0.file.lastComponent.map { "\($0)" } }
            #expect(stage.dumps().sorted() == (names + names.map { $0 + ".proof" } + ["made", "note.txt", "release-1.dump", "\(stage.word)-5.dump"]).sorted())
            #expect(try vault.newest() == made.last)
        }

        @Test
        func `a dump that cannot be removed stays in the list, for the next release to remove`() throws {
            let shelf = Release.Server.Vault.Shelf(folder: stage.folder, product: stage.word)
            try stage.tools.write("backup/\(stage.word)-7.dump/taken", "")
            try stage.tools.write("backup/made", "7\n8\n9\n")
            shelf.prune(keeping: 0, at: .init(secondsSinceUnixEpoch: 9))
            #expect(try stage.tools.text("backup/made") == "7\n")
        }

        @Test
        func `the backups of a PostgreSQL keep the laws of a vault`() throws {
            let vault = try stage.vault
            let address = try Release.Server.Database.Address(stage.address)
            let schemas: [ISO.`9075`.`2`.Identifier] = [.init("app"), .init("public")]
            #expect(try Release.Server.Vault.Laws.newest(vault, schemas, at: address))
            stage.state.withLock { $0.later += .seconds(2) }
            #expect(try Release.Server.Vault.Laws.holding(vault, schemas, at: address, migrations: [Self.second]))
            stage.state.withLock { $0.later += .seconds(2) }
            #expect(try Release.Server.Vault.Laws.restoring(vault, schemas, at: address))
        }
    }
#endif
