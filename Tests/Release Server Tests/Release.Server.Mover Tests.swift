#if Server
    import Testing
    import Release_Server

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
    }
#endif
