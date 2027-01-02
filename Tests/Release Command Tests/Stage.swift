#if Command
    import Environment
    import File_System
    import File_System_Interface
    import Process
    import Process_Interface
    import Synchronization
    import Testing
    import Time
    @testable import Release_Command
    @testable import Release_Server

    final class Stage: Sendable {
        struct State: Sendable {
            var log: [Swift.String] = []
            var steps: [Swift.String] = []
            var ran: [Process.Spawn.Configuration] = []
            var later: Swift.Duration = .zero
            var pushing: Swift.Duration = .zero
            var deployed = false
            var statements: [Swift.String] = []
        }

        static let host = Environment.read("POSTGRES_HOST")

        static let secret = Environment.read("POSTGRES_PASSWORD")

        static var tool: [Swift.String: Swift.String] {
            var tool = [
                "PGHOST": host ?? "localhost", "PGPORT": Environment.read("POSTGRES_PORT") ?? "5432",
                "PGUSER": Environment.read("POSTGRES_USER") ?? "swift", "PGDATABASE": Environment.read("POSTGRES_DB") ?? "swift_test",
            ]
            tool["PGPASSWORD"] = secret
            return tool
        }

        static let commit = Swift.String(repeating: "c1", count: 20)

        static let password = "p4ssw0rd-of-the-live-database"

        // SAFETY: a Mutex, not an actor: the closures of a release are synchronous, and none awaits while it holds these fields.
        let state = Mutex(State())

        let tools = Tools()

        let word: Swift.String

        init() throws {
            var generator = SystemRandomNumberGenerator()
            word = "t" + Swift.String(generator.next(), radix: 36)
            try sql("CREATE ROLE \(user) LOGIN PASSWORD '\(Self.password)'")
            try sql("CREATE DATABASE \(live) OWNER \(user) TEMPLATE template0")
            try sql(
                """
                CREATE SCHEMA app; CREATE SCHEMA other;
                CREATE TABLE app.migrations (name text); INSERT INTO app.migrations VALUES ('Version 1');
                CREATE TABLE app.people (email text); INSERT INTO app.people VALUES ('a@b.example'), ('c@d.example');
                CREATE TABLE public.pages (path text); CREATE TABLE other.kept_out (x int); CREATE TABLE public.spatial_ref_sys (srid int);
                GRANT ALL ON SCHEMA app, public TO \(user); GRANT ALL ON ALL TABLES IN SCHEMA app, public TO \(user);
                """,
                in: live
            )
        }

        deinit {
            for statement in ["DROP DATABASE IF EXISTS \(live) WITH (FORCE)", "DROP ROLE IF EXISTS \(user)"] {
                do throws(Release.Server.Cause) { try sql(statement) } catch { Issue.record("\(statement): \(error)") }
            }
        }

        var user: Swift.String { "user_\(word)" }

        var live: Swift.String { "live_\(word)" }

        var folder: Path::Path { tools.folder / ("backup" as Path::Path) }

        @discardableResult
        func sql(_ text: Swift.String, in database: Swift.String? = nil) throws(Release.Server.Cause) -> Swift.String {
            var configuration = Process.Spawn.Configuration(
                executable: "/usr/bin/env",
                arguments: ["psql", "--no-psqlrc", "--quiet", "--no-align", "--tuples-only", "--set", "ON_ERROR_STOP=1", "--command", text],
                stdout: .pipe,
                stderr: .pipe
            )
            for (name, value) in Self.tool { configuration.changes[name] = Swift.Array(value.utf8) }
            if let database { configuration.changes["PGDATABASE"] = Swift.Array(database.utf8) }
            let ran = try Release.Server.Cause.of("psql could not be run") { () throws(Process.Error) in try Process.Running.spawn(configuration) }
            guard ran.succeeded else { throw ran.cause }
            return Swift.String(ran.output.trimming(where: \.isWhitespace))
        }

        var program: Process.Program {
            Process.Program(
                running: .init { input throws(Process.Error) in
                    self.state.withLock { $0.ran.append(input.configuration) }
                    return try Process.Running.spawn(input.configuration)
                },
                path: Release.Server.Command.path(existing: nil, home: tools.folder)
            )
        }

        var server: Release.Server {
            get throws {
                let plain = try Tools.server()
                return Release.Server(
                    product: .init(_unchecked: word),
                    repository: plain.repository,
                    image: plain.image,
                    health: plain.health,
                    toolchain: plain.toolchain,
                    platform: plain.platform,
                    database: .init(addon: "live", schemas: [.init("app"), .init("public")], backup: "backup", variable: try .init("DATABASE_URL"))
                )
            }
        }

        var local: Release.Server.Local {
            get throws {
                let tool = Self.tool
                let password = Self.secret.map { ":\($0)" } ?? ""
                return try .init("postgres://\(tool["PGUSER"] ?? "")\(password)@\(tool["PGHOST"] ?? ""):\(tool["PGPORT"] ?? "")/postgres?sslmode=disable")
            }
        }

        @Sendable
        func now() -> Time.Instant { .realtime().advanced(by: state.withLock { $0.later }) }

        var vault: Release.Server.Vault {
            get throws { .files(in: folder, product: word, local: try local, program: program, now: now) }
        }

        func note(_ step: Swift.String) { state.withLock { $0.steps.append(step) } }

        var address: Swift.String {
            let tool = Self.tool
            return "postgres://\(user):\(Self.password)@\(tool["PGHOST"] ?? ""):\(tool["PGPORT"] ?? "")/\(live)?sslmode=disable"
        }

        func machine(at address: Swift.String? = nil) throws -> Release.Server.Machine {
            let plain = Tools.services
            let commit = try Git.Object.ID(Self.commit)
            let given = address ?? self.address
            return Release.Server.Machine(
                source: .init(
                    prepare: { _ in .init(head: commit) },
                    commit: { _ in .init(id: commit) },
                    join: { _ in },
                    contains: { _ in true },
                    checkout: { _ in },
                    place: { _ in },
                    head: { _ in commit },
                    resolved: { _ in Tools.pins(["json": Self.commit]) },
                    manifest: { _ in nil },
                    migrating: { _ in nil },
                    record: { _ in .recorded }
                ),
                builder: .init(resolve: { _ in [] }, fetch: { _ in }, clear: { _ in }, build: { _ in }, page: { _ in }, test: { _ in }, require: { _ in }),
                registry: .init(
                    kept: { _ in nil },
                    build: { _ in },
                    push: { input in
                        self.state.withLock {
                            $0.steps.append("push")
                            $0.later += $0.pushing
                        }
                        return input.tag
                    },
                    prune: { _ in },
                    settle: { _ in },
                    healthy: { _ in [] }
                ),
                engine: .init(
                    network: plain.engine.network,
                    start: { input throws(Release.Server.Cause) in try plain.engine.start(input.container) },
                    execute: { _ in "" },
                    run: { input throws(Release.Server.Cause) in
                        self.note("migrate")
                        guard let database = input.environment.values.first.flatMap({ $0.split(separator: "/").last?.split(separator: "?").first }) else {
                            throw .init("no database was given")
                        }
                        do {
                            for statement in self.state.withLock({ $0.statements }) { try self.sql(statement, in: Swift.String(database)) }
                        } catch let error as Release.Server.Cause {
                            throw error
                        } catch {
                            throw .init("\(error)")
                        }
                        return ""
                    },
                    address: { _ in nil },
                    state: { _ in .stopped },
                    log: { _ in "" },
                    remove: { _ in }
                ),
                web: .init { _ in .init(status: .ok) },
                host: .init(
                    running: { _ in nil },
                    deploy: { _ in
                        self.state.withLock {
                            $0.steps.append("deploy")
                            $0.deployed = true
                        }
                        return .init(commit: commit, said: "")
                    },
                    deployments: { _ in self.state.withLock { $0.deployed ? [.init(id: "d1", commit: commit, state: .running)] : [] } },
                    address: { _ throws(Release.Server.Cause) in try .init(given) },
                    database: { _ throws(Release.Server.Cause) in try .init(given) }
                ),
                publisher: .init { _ in .tokenless },
                queue: .init(take: { _ in nil }, others: { _ in [] }, move: { _ in true }, end: { _ in }, stopped: { _ in false }, give: { _ in }),
                vault: try vault,
                now: now,
                pause: { _ in },
                log: { line in self.state.withLock { $0.log.append(line) } }
            )
        }

        func dumps() -> [Swift.String] {
            Swift.String(Tools.shell.run(["ls", folder.string]).output).split(separator: "\n").map(Swift.String.init)
        }

        func scratches() throws -> Swift.String { try sql(Release.Server.Vault.names(word).listing) }

        func mode(_ path: Path::Path) -> Swift.String {
            Swift.String(Tools.shell.run(["sh", "-c", "stat -c %a \"$0\" 2>/dev/null || stat -f %Lp \"$0\"", path.string]).output.trimming(where: \.isWhitespace))
        }
    }
#endif
