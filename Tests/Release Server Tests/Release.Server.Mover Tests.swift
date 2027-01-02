#if Server
    import Interface
    import Interface_Test_Support
    import Synchronization
    import Testing
    import Release_Server
    import Release_Test_Support

    @Suite
    struct `Release.Server.Mover Tests` {
        @Test
        func `a machine that was given no mover refuses every part of a move`() throws {
            let mover = Release.Server.Mover.none
            let refusal = Release.Server.Cause("this machine moves no schema")
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            let scratch = Release.Server.Scratch(name: .init("copy"), address: World.uri("postgres://me@db.example/copy"))
            let backup = Release.Server.Backup(file: "/b/product-1.dump", made: .init(secondsSinceUnixEpoch: 1))
            #expect(throws: refusal) { try mover.standing(of: .init("app"), at: address) }
            #expect(throws: refusal) { try mover.freeze(.init("app"), at: address) }
            #expect(throws: refusal) { try mover.thaw(.init("app"), at: address) }
            #expect(throws: refusal) { try mover.carry(.init("app"), of: scratch, beside: backup, to: address, as: .init("app")) }
            #expect(throws: refusal) { try mover.rename(.init("app"), to: .init("app_old"), at: address) }
            #expect(throws: refusal) { try mover.contents(of: .init("app"), at: address) }
        }

        @Test
        func `a freeze refuses every write until the thaw, and neither changes what the schema holds`() throws {
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            let mover = Schemas([.init("app")]).mover
            #expect(try Release.Server.Mover.Laws.freezing(mover, .init("app"), at: address))
            let open = Release.Server.Mover(answering: Interface.Replaced(mover, Release.Server.Mover.Freeze.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Mover.Laws.freezing(open, .init("app"), at: address))
            let stuck = Release.Server.Mover(answering: Interface.Replaced(mover, Release.Server.Mover.Thaw.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Mover.Laws.freezing(stuck, .init("app"), at: address))
        }

        @Test
        func `a renamed schema is found under its new name only, with all it held`() throws {
            let address = try Release.Server.Database.Address("postgres://me@db.example/data")
            #expect(try Release.Server.Mover.Laws.renaming(Schemas([.init("app")]).mover, .init("app"), to: .init("old"), at: address))
            let schemas = Schemas([.init("app")])
            let copying = Release.Server.Mover(
                answering: Interface.Replaced(schemas.mover, Release.Server.Mover.Rename.self) { input throws(Release.Server.Cause) in
                    schemas.frozen.withLock { $0[input.name] = false }
                    return []
                }
            )
            #expect(try !Release.Server.Mover.Laws.renaming(copying, .init("app"), to: .init("old"), at: address))
        }
    }
#endif
