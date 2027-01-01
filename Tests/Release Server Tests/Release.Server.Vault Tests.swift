#if Server
    import Testing
    import Time
    @testable import Release_Server

    @Suite
    struct `Release.Server.Vault Tests` {
        @Test
        func `a machine that keeps no backups refuses each step of one`() throws {
            let vault = Release.Server.Vault.none
            let none = Release.Server.Cause("this machine keeps no backups")
            let backup = Release.Server.Backup(file: "/backup/product-7.dump", made: .init(secondsSinceUnixEpoch: 7))
            let scratch = Release.Server.Scratch(name: .init("copy"), address: try .init("postgres://me@db.example/copy"))
            let commit = try Git.Object.ID(String(repeating: "a1", count: 20))
            #expect(throws: none) { try vault.dump([], at: .init("postgres://me@db.example/data")) }
            #expect(throws: none) { try vault.newest() }
            #expect(throws: none) { try vault.restore(backup, schemas: []) }
            #expect(throws: none) { try vault.migrations(in: scratch) }
            #expect(throws: none) { try vault.objects(in: scratch) }
            #expect(throws: none) { try vault.drop(scratch) }
            #expect(throws: none) { try vault.record(.init(backup: backup, commit: commit, made: backup.made, migrations: [])) }
            #expect(throws: none) { try vault.hold(backup, migrations: []) }
            #expect(throws: none) { try vault.retained() }
        }
    }
#endif
