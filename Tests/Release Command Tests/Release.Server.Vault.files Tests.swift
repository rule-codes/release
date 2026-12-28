#if Command
    import Process
    import Testing
    import Time
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Vault.files Tests` {
        let tools = Tools()

        func vault() throws -> Release.Server.Vault {
            .files(in: tools.folder, product: "product", local: try .named(nil, user: "me"), program: tools.program(), now: { .init(secondsSinceUnixEpoch: 7) })
        }

        @Test
        func `a dump that did not get its name is no backup`() throws {
            tools.answer("sh -c", Tools.output())
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            #expect(throws: Release.Server.Cause("the finished dump did not get its name \(tools.folder)/product-7.dump")) { try vault().dump([.init("app")], at: address) }
        }

        @Test
        func `a copy that could not be made and could not be removed is named, since it may hold data`() throws {
            tools.answer("pg_restore", Tools.output(1, error: "cut short"))
            tools.answer("dropdb", Tools.output(1, error: "in use"))
            let backup = Release.Server.Backup(file: try tools.path("product-7.dump"), made: .init(secondsSinceUnixEpoch: 7))
            let said = """
                pg_restore failed: exit status 1
                cut short
                the scratch database release_restore_product_7 was not dropped, and may hold a copy of the data:
                dropdb failed: exit status 1
                in use
                """
            #expect(throws: Release.Server.Cause(said)) { try vault().restore(backup, schemas: [.init("app")]) }
        }

        @Test
        func `the copies of a product are named by its letters and digits`() {
            let names = Release.Server.Vault.names("Rule-codes 2é")
            #expect(names.prefix == "release_restore_Rule_codes_2__")
            #expect(names.listing == "SELECT datname FROM pg_database WHERE starts_with(datname, 'release_restore_Rule_codes_2__')")
        }
    }
#endif
