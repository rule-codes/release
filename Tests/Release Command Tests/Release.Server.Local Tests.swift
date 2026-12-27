#if Command
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Local Tests` {
        @Test
        func `the local PostgreSQL is the user's own unless the machine names one, and a container reaches it by the engine's name`() throws {
            let own = try Release.Server.Local.named(nil, user: "me")
            #expect(own.address.settings == ["PGHOST": "127.0.0.1", "PGPORT": "5432", "PGUSER": "me", "PGDATABASE": "postgres", "PGSSLMODE": "disable"])
            #expect("\(try own.scratch(.init("copy")).address)" == "postgres://me@host.docker.internal:5432/copy?sslmode=disable")
            let named = try Release.Server.Local.named("postgres://swift@db.example:55439/postgres", user: "me")
            #expect("\(try named.scratch(.init("copy")).address)" == "postgres://swift@db.example:55439/copy?sslmode=require")
            #expect(throws: Release.Server.Cause.self) { try Release.Server.Local.named("nothing", user: nil) }
        }

        @Test
        func `the machine of a server with a database keeps its dumps under the home folder`() throws {
            let tools = Tools()
            let plain = try Tools.server()
            let server = Release.Server(
                product: plain.product,
                repository: plain.repository,
                image: plain.image,
                health: plain.health,
                toolchain: plain.toolchain,
                platform: plain.platform,
                database: .init(addon: "product-db", schemas: [.init("app")], backup: "Library/Application Support/product/backup", variable: try .init("DATABASE_URL"))
            )
            let machine = try Release.Server.Command.machine(for: server, home: tools.folder, program: tools.program(), services: { _ in Tools.services })
            #expect(try machine.vault.newest() == nil)
            #expect(throws: Release.Server.Cause.self) { try machine.vault.dump([.init("app")], at: .init("postgres://me@db.example/data")) }
            #expect(tools.ran.contains("mkdir -p \(tools.folder)/Library/Application Support/product/backup"))
        }
    }
#endif
