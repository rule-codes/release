#if Command
    import Process
    import Process_Interface
    import Synchronization
    import Release_Test_Support
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite(.enabled(if: Stage.host != nil, "needs a PostgreSQL, named by POSTGRES_HOST"))
    struct `Release.Server.Mover.postgres Tests` {
        static let refused = "the schema app is frozen while it moves to another database: this write is refused, and reads go on"

        let pair: Pair

        init() throws { pair = try Pair() }

        @Test
        func `a frozen schema refuses every write with a clear text, reads go on, and a thaw undoes it`() throws {
            let machine = try pair.machine
            let before = try pair.contents()
            for _ in 0..<2 { try machine.freeze(Pair.old) }
            #expect(pair.log == Swift.Array(repeating: #"the schema "app" of old is frozen: its 5 tables refuse every write, and reads go on"#, count: 2))
            let writes = [
                "INSERT INTO people (email) VALUES ('e@f.example')", "UPDATE people SET state = 'old'", "DELETE FROM people WHERE false", "TRUNCATE parts",
                "INSERT INTO parts_2026 VALUES ('2026-01-01', 2)", "UPDATE old SET email = 'x'", "INSERT INTO \"every type\" DEFAULT VALUES",
            ]
            for write in writes {
                let cause = #expect(throws: Release.Server.Cause.self) { try pair.sql(write, at: Pair.old) }
                #expect(cause?.text.contains(Self.refused) == true, "\(write): \(cause?.text ?? "")")
            }
            let replica = #expect(throws: Release.Server.Cause.self) {
                try pair.stage.sql("SET session_replication_role = replica; DELETE FROM app.people", in: pair.stage.live)
            }
            #expect(replica?.text.contains(Self.refused) == true)
            #expect(try pair.sql("SELECT count(*) FROM people", at: Pair.old) == "3")
            #expect(try pair.contents() == before)

            for _ in 0..<2 { try machine.thaw(Pair.old) }
            #expect(pair.log.last == #"the schema "app" of old is thawed: its 5 tables take writes"#)
            _ = try pair.sql("INSERT INTO people (email) VALUES ('e@f.example')", at: Pair.old)
            #expect(try pair.sql("SELECT count(*) FROM pg_trigger WHERE tgname = 'release_frozen'", at: Pair.old) == "0")
            #expect(try pair.sql("SELECT count(*) FROM pg_proc WHERE proname = 'release_frozen'", at: Pair.old) == "0")
        }

        @Test
        func `a table made after the freeze makes the schema no longer frozen, until it is frozen again`() throws {
            let machine = try pair.machine
            try machine.freeze(Pair.old)
            _ = try pair.sql("CREATE TABLE later (x int)", at: Pair.old)
            let said = try pair.refusal { machine throws(Release.Server.Failure) in try machine.move(Pair.old, to: Pair.new) }
            #expect(
                said == """
                    the schema was not moved; its source is as it was:
                    the schema "app" of old is not frozen: 5 of its 6 tables refuse writes
                    nothing was written in the target
                    """
            )
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
        }

        @Test
        func `a schema moves whole under a name with a space, and back under a new name`() throws {
            let machine = try pair.machine
            _ = try pair.sql("ALTER TABLE parts ADD COLUMN y int; ALTER TABLE parts DROP COLUMN x", at: Pair.old)
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
            #expect(pair.log.last == #"the schema "app" of old and the schema "my app" of new hold the same"#)
            #expect(pair.log.contains(#"the text of these functions may name the schema "app", which a new name does not change: "my app".counted()"#))
            #expect(try pair.schemas(in: pair.next) == "my app public")
            #expect(try pair.sql("SELECT count(*) FROM pg_trigger WHERE tgname = 'release_frozen'", at: Pair.new) == "0")
            #expect(try pair.sql("INSERT INTO \"every type\" (person) VALUES (1) RETURNING n", at: Pair.new) == "32")
            #expect(try pair.sql("SELECT \"of\" FROM \"every type\" WHERE a = 1", at: Pair.new) == "people")
            #expect(try pair.stage.scratches().isEmpty)
            #expect(!pair.stage.dumps().contains { $0.hasSuffix(".moved") })

            pair.stage.state.withLock { $0.later += .seconds(2) }
            let taken = try pair.refusal { machine throws(Release.Server.Failure) in try machine.move(Pair.old, to: Pair.new) }
            #expect(taken.contains(#"there is already the schema "my app" of new; a move writes only a schema that it makes"#))

            let before = try pair.contents()
            try machine.freeze(Pair.new)
            try machine.move(Pair.new, to: Pair.back)
            #expect(pair.log.last == #"the schema "my app" of new and the schema "app ""back""" of old hold the same"#)
            #expect(try pair.sql("SELECT count(*) FROM \"every type\"", at: Pair.back) == "5")
            #expect(try pair.contents() == before)
            #expect(try pair.mover.standing(of: Pair.old.name, at: .init(pair.stage.address))?.refusing == true)
        }

        @Test
        func `the way back puts a write made after the switch under the name the old server reads, and keeps the old schema`() throws {
            let machine = try pair.machine
            let kept = Release.Server.Database.Schema(addon: "old", name: .init("app before"))
            #expect(
                try pair.refusal { machine throws(Release.Server.Failure) in try machine.rename(Pair.old, to: kept) }
                    == "the schema kept its name:\nthe schema \"app\" of old is not frozen: 0 of its 5 tables refuse writes"
            )
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
            _ = try pair.sql("INSERT INTO people (email) VALUES ('after@switch.example')", at: Pair.new)
            try machine.freeze(Pair.new)
            #expect(try pair.refusal { machine throws(Release.Server.Failure) in try machine.rename(Pair.old, to: Pair.old) }.contains("there is already"))
            try machine.rename(Pair.old, to: kept)
            #expect(pair.log.last == #"the schema "app" of old is now the schema "app before" of old, and still frozen"#)
            pair.stage.state.withLock { $0.later += .seconds(2) }
            try machine.move(Pair.new, to: Pair.old)
            #expect(try pair.sql("SELECT count(*) FROM people WHERE email = 'after@switch.example'", at: Pair.old) == "1")
            #expect(try pair.sql("SELECT count(*) FROM people", at: kept) == "3")
            #expect(throws: Release.Server.Cause.self) { try pair.sql("DELETE FROM people", at: kept) }
            _ = try pair.sql("INSERT INTO people (email) VALUES ('back@home.example')", at: Pair.old)
        }

        @Test
        func `a copy leaves its source taking writes, and writes only a schema that it makes`() throws {
            let machine = try pair.machine
            let before = try pair.contents()
            try machine.copy(Pair.old, to: Pair.new)
            #expect(try pair.contents() == before)
            #expect(try pair.mover.contents(of: Pair.new.name, at: .init(pair.stage.address.replacing(pair.stage.live, with: pair.next))) == before)
            _ = try pair.sql("INSERT INTO people (email) VALUES ('still@writes.example')", at: Pair.old)
            pair.stage.state.withLock { $0.later += .seconds(2) }
            #expect(try pair.refusal { machine throws(Release.Server.Failure) in try machine.copy(Pair.old, to: Pair.new) }.contains("there is already"))
        }

        @Test
        func `a source that takes writes and a schema that is not there are refused`() throws {
            let open = try pair.refusal { machine throws(Release.Server.Failure) in try machine.move(Pair.old, to: Pair.new) }
            #expect(open.contains(#"the schema "app" of old is not frozen: 0 of its 5 tables refuse writes"#))
            let absent = Release.Server.Database.Schema(addon: "old", name: .init("gone"))
            #expect(try pair.refusal { machine throws(Release.Server.Failure) in try machine.freeze(absent) } == "the schema was not frozen:\nthere is no schema \"gone\" of old")
            #expect(try pair.refusal { machine throws(Release.Server.Failure) in try machine.thaw(absent) } == "the schema was not thawed:\nthere is no schema \"gone\" of old")
            #expect(try pair.schemas(in: pair.next) == "public")
            #expect(pair.stage.dumps().isEmpty)
        }

        @Test
        func `a table larger than one piece moves whole and in its own order`() throws {
            _ = try pair.sql("CREATE TABLE long (n int, r text); INSERT INTO long SELECT i, repeat(md5(i::text), 100) FROM generate_series(1, 4000) i", at: Pair.old)
            let machine = try pair.machine
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
            #expect(try pair.sql("SELECT count(*) FROM (SELECT n, row_number() OVER (ORDER BY ctid) AS place FROM long) l WHERE n = place", at: Pair.new) == "4000")
            #expect(try pair.schemas(in: pair.next) == "my app public")
            #expect(try pair.stage.sql("SELECT count(*) FROM pg_extension WHERE extname = 'pgcrypto'", in: pair.next) == "0")
            #expect(!pair.stage.dumps().contains { $0.hasSuffix(".piece") })
        }

        @Test
        func `a restore that fails halfway leaves nothing in the target and the source as it was`() throws {
            try pair.stage.sql(
                """
                CREATE FUNCTION public.stop() RETURNS event_trigger LANGUAGE plpgsql AS 'BEGIN RAISE EXCEPTION ''no index today''; END';
                CREATE EVENT TRIGGER stop ON ddl_command_end WHEN TAG IN ('CREATE INDEX') EXECUTE FUNCTION public.stop()
                """,
                in: pair.next
            )
            let machine = try pair.machine
            try machine.freeze(Pair.old)
            let before = try pair.contents()
            let said = try pair.refusal { machine throws(Release.Server.Failure) in try machine.move(Pair.old, to: Pair.new) }
            #expect(said.hasPrefix("the schema was not moved; its source is as it was:\npg_restore failed: exit status 1"))
            #expect(said.contains("no index today"))
            #expect(said.hasSuffix("the target holds nothing of this move"))
            #expect(try pair.schemas(in: pair.next) == "public")
            #expect(try pair.stage.scratches().isEmpty)
            #expect(try pair.contents() == before)
            #expect(try pair.mover.standing(of: Pair.old.name, at: .init(pair.stage.address))?.refusing == true)

            try pair.stage.sql("DROP EVENT TRIGGER stop", in: pair.next)
            pair.stage.state.withLock { $0.later += .seconds(2) }
            try machine.move(Pair.old, to: Pair.new)
        }

        @Test
        func `each thing changed after a move is found by a comparison, which names it and fails`() throws {
            let machine = try pair.machine
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
            let changes = [
                ("UPDATE people SET state = 'old' WHERE id = 2", "table people"),
                ("DELETE FROM parts", "table parts_2026"),
                ("SELECT nextval('numbers')", "sequence numbers"),
                ("SELECT setval('fresh', 3, true)", "sequence fresh"),
                ("ALTER TABLE people ALTER COLUMN state DROP NOT NULL", "column people.state"),
                ("DROP INDEX lowered", "index lowered"),
                ("ALTER TABLE people DROP CONSTRAINT people_state_check", "constraint people.people_state_check"),
                ("UPDATE migrations SET name = 'Version 9' WHERE name = 'Version 1'", "migration migrations: Version 9"),
            ]
            for (change, name) in changes {
                #expect(!pair.log.contains { $0.hasPrefix("differs: \(name)\n") })
                _ = try pair.sql(change, at: Pair.new)
                let said = try pair.refusal { machine throws(Release.Server.Failure) in try machine.compare(Pair.old, with: Pair.new) }
                #expect(said.hasPrefix("source and target are not proved the same:"))
                #expect(pair.log.contains { $0.hasPrefix("differs: \(name)\n") }, "\(name)")
            }
        }

        @Test
        func `the digest of a table does not depend on the order of its rows, and counts each copy of a row`() throws {
            func value() throws -> Swift.String? { try pair.contents().entries.first { $0.kind == .table && $0.name == "copies" }?.value }
            _ = try pair.sql("CREATE TABLE copies (t int, y text); INSERT INTO copies VALUES (1, 'a'), (2, 'b'), (2, 'b')", at: Pair.old)
            let first = try value()
            #expect(first?.hasPrefix("3 rows, digest ") == true)
            _ = try pair.sql("TRUNCATE copies; INSERT INTO copies VALUES (2, 'b'), (1, 'a'), (2, 'b')", at: Pair.old)
            #expect(try value() == first)
            for other in ["(2, 'b'), (1, 'a'), (1, 'a')", "(1, 'a'), (2, 'b'), (2, 'c')"] {
                _ = try pair.sql("TRUNCATE copies; INSERT INTO copies VALUES \(other)", at: Pair.old)
                #expect(try value() != first)
            }
        }

        @Test
        func `the addresses are in no argument and no line of a move`() throws {
            let machine = try pair.machine
            try machine.freeze(Pair.old)
            try machine.move(Pair.old, to: Pair.new)
            let shown = pair.log + pair.stage.state.withLock { $0.ran }.flatMap(\.arguments)
            for part in [Stage.password, pair.stage.user, pair.stage.live, pair.next] { #expect(!shown.contains { $0.contains(part) }) }
        }

        @Test
        func `a freeze and a new name in a PostgreSQL keep the laws of a mover`() throws {
            let address = try Release.Server.Database.Address(pair.stage.address)
            #expect(try Release.Server.Mover.Laws.freezing(pair.mover, Pair.old.name, at: address))
            #expect(try Release.Server.Mover.Laws.renaming(pair.mover, Pair.old.name, to: .init("app before"), at: address))
        }
    }
#endif
