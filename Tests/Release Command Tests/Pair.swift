#if Command
    import Process
    import Synchronization
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    final class Pair: Sendable {
        static let types = """
            SET ROLE %user%; DROP SCHEMA app CASCADE; CREATE SCHEMA app; SET search_path = app;
            CREATE TYPE mood AS ENUM ('glad', 'sad'); CREATE DOMAIN age AS int CHECK (VALUE >= 0); CREATE TYPE point2 AS (x int, y text);
            CREATE TABLE migrations (name text PRIMARY KEY, applied timestamptz NOT NULL DEFAULT now());
            INSERT INTO migrations (name) VALUES ('Version 1'), ('It''s | version 2');
            CREATE TABLE people (id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, email varchar(80) UNIQUE, state varchar NOT NULL DEFAULT 'new' CHECK (state IN ('new', 'old')));
            INSERT INTO people (email) VALUES ('a@b.example'), ('c@d.example'), (NULL);
            CREATE SEQUENCE numbers START 7 INCREMENT 5; CREATE SEQUENCE fresh START 3; SELECT nextval('numbers');
            CREATE TABLE "every type" (
                n int DEFAULT nextval('numbers'), person bigint REFERENCES people (id) ON DELETE CASCADE,
                a smallint, b bigint, c numeric(30, 10), d real, e double precision, f boolean, g text, h char(4), i bytea, j uuid,
                k timestamptz, l timestamp, m date, o time, p interval, q json, r jsonb, s text[], t int[][], u mood, v age, w point2,
                x int8range, y inet, z tsvector, "of" regclass, twice int GENERATED ALWAYS AS (a * 2) STORED);
            INSERT INTO "every type" (person, a, b, c, d, e, f, g, h, i, j, k, l, m, o, p, q, r, s, t, u, v, w, x, y, z, "of") VALUES
                (1, 1, 9223372036854775807, 12345678901234567890.0123456789, 0.1, 0.1::float8 + 0.2::float8, true, E'line\\nnext | tab\\t', 'ab', '\\x00ff10',
                '0f0e0d0c-0b0a-0908-0706-050403020100', '2026-03-29 01:30:00.123456+00', '2026-03-29 02:30:00', '0044-03-15 BC', '23:59:59.999999',
                '1 mon 2 days 03:04:05.6', '{"b": 1,  "a": [null]}', '{"b": 1, "a": "é"}', ARRAY['a,b', NULL, '"'], '{{1,2},{3,4}}', 'sad', 3, ROW(1, 'y'),
                '[1,5)', '192.0.2.1/24', 'fat:1 cat:2', 'app.people'),
                (NULL, NULL, NULL, 'NaN', 'Infinity', '-0', false, '', NULL, '', NULL, 'infinity', NULL, NULL, NULL, NULL, 'null', 'null', '{}', NULL, NULL, NULL, NULL, 'empty', NULL, '', NULL);
            INSERT INTO "every type" SELECT FROM generate_series(1, 2);
            CREATE INDEX lowered ON people (lower(email)) WHERE state <> 'old';
            CREATE TABLE parts (day date, x int) PARTITION BY RANGE (day); CREATE TABLE parts_2026 PARTITION OF parts FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');
            INSERT INTO parts VALUES ('2026-05-05', 1);
            CREATE VIEW old AS SELECT * FROM people WHERE state = 'old';
            CREATE FUNCTION counted() RETURNS bigint LANGUAGE sql AS 'SELECT 1::bigint /* app.people */';
            """

        let stage: Stage

        let mover: Release.Server.Mover

        init() throws {
            stage = try Stage()
            mover = .postgres(local: try stage.local, program: stage.program)
            try stage.sql("ALTER SCHEMA app OWNER TO \(stage.user); ALTER TABLE app.people OWNER TO \(stage.user); ALTER TABLE app.migrations OWNER TO \(stage.user)", in: stage.live)
            try stage.sql(Self.types.replacing("%user%", with: stage.user), in: stage.live)
            try stage.sql("CREATE DATABASE \(next) OWNER \(stage.user) TEMPLATE template0")
        }

        deinit {
            do throws(Release.Server.Cause) { try stage.sql("DROP DATABASE IF EXISTS \(next) WITH (FORCE)") } catch { Issue.record("\(next): \(error)") }
        }

        var next: Swift.String { "next_\(stage.word)" }

        static let old = Release.Server.Database.Schema(addon: "old", name: .init("app"))

        static let new = Release.Server.Database.Schema(addon: "new", name: .init("my app"))

        static let back = Release.Server.Database.Schema(addon: "old", name: .init("app \"back\""))

        var machine: Release.Server.Machine {
            get throws {
                let plain = try stage.machine()
                let address = stage.address
                let names = (stage.live, next)
                return Release.Server.Machine(
                    source: plain.source,
                    builder: plain.builder,
                    registry: plain.registry,
                    engine: plain.engine,
                    web: plain.web,
                    host: .init(
                        running: { _ in nil },
                        deploy: { _ throws(Release.Server.Cause) in throw .init("a move deploys nothing") },
                        deployments: { _ in [] },
                        address: { _ throws(Release.Server.Cause) in throw .init("a move asks the account, not the application") },
                        database: { input throws(Release.Server.Cause) in try .init(input.addon == "new" ? address.replacing(names.0, with: names.1) : address) }
                    ),
                    publisher: plain.publisher,
                    queue: plain.queue,
                    moves: try .files(in: stage.folder, product: stage.word, local: stage.local, program: stage.program, now: stage.now),
                    mover: mover,
                    now: plain.now,
                    pause: plain.pause,
                    log: plain.log
                )
            }
        }

        var log: [Swift.String] { stage.state.withLock { $0.log } }

        func sql(_ text: Swift.String, at schema: Release.Server.Database.Schema) throws -> Swift.String {
            try stage.sql("SET ROLE \(stage.user); SET search_path = \(schema.name.delimited); " + text, in: schema.addon == "new" ? next : stage.live)
        }

        func contents() throws -> Release.Server.Contents { try mover.contents(of: Self.old.name, at: .init(stage.address)) }

        func schemas(in database: Swift.String) throws -> Swift.String {
            try stage.sql("SELECT string_agg(nspname, ' ' ORDER BY nspname) FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'", in: database)
        }

        func refusal(_ act: (Release.Server.Machine) throws(Release.Server.Failure) -> Void) throws -> Swift.String {
            let machine = try machine
            do throws(Release.Server.Failure) { try act(machine) } catch { return error.reason }
            Issue.record("nothing was refused")
            return ""
        }
    }
#endif
