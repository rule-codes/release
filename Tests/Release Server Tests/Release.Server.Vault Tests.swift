#if Server
    import Interface
    import Interface_Test_Support
    import Synchronization
    import Testing
    import Time
    import Release_Test_Support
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

        @Test
        func `the backup made last is the newest, and is kept`() throws {
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            let vault = Backups().vault
            for _ in 0..<2 { #expect(try Release.Server.Vault.Laws.newest(vault, [.init("app")], at: address)) }
            let backups = Backups()
            let oldest = Release.Server.Vault(
                answering: Interface.Replaced(backups.vault, Release.Server.Vault.Newest.self) { _ throws(Release.Server.Cause) in backups.state.withLock(\.made.first) }
            )
            _ = try oldest.dump([.init("app")], at: address)
            #expect(try !Release.Server.Vault.Laws.newest(oldest, [.init("app")], at: address))
        }

        @Test
        func `a backup held for its migrations is kept with their names`() throws {
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            let migrations: [Release.Server.Migration] = [.init("Version 2"), .init("Version 3")]
            #expect(try Release.Server.Vault.Laws.holding(Backups().vault, [.init("app")], at: address, migrations: migrations))
            let loose = Release.Server.Vault(answering: Interface.Replaced(Backups().vault, Release.Server.Vault.Hold.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Vault.Laws.holding(loose, [.init("app")], at: address, migrations: migrations))
        }

        @Test
        func `each restore of a backup gives the same copy, and a dropped copy cannot be read`() throws {
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            #expect(try Release.Server.Vault.Laws.restoring(Backups().vault, [.init("app")], at: address))
            let left = Release.Server.Vault(answering: Interface.Replaced(Backups().vault, Release.Server.Vault.Drop.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Vault.Laws.restoring(left, [.init("app")], at: address))
            let empty = Release.Server.Vault(
                answering: Interface.Replaced(Backups().vault, Release.Server.Vault.Objects.self) { _ throws(Release.Server.Cause) in throw .init("no such database") }
            )
            #expect(throws: Release.Server.Cause("no such database")) { try Release.Server.Vault.Laws.restoring(empty, [.init("app")], at: address) }
        }
    }
#endif
