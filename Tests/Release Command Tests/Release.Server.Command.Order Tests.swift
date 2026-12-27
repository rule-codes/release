#if Command
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Command.Order Tests` {
        @Test
        func `a founder release and a rollback start at once, without an update of the command`() {
            #expect(!Release.Server.Command.Order.release(.founder(newest: []), migrating: []).renews)
            #expect(!Release.Server.Command.Order.rollback.renews)
            #expect(Release.Server.Command.Order.release(.normal, migrating: []).renews)
            #expect(Release.Server.Command.Order.update.renews)
            #expect(!Release.Server.Command.Order.backup.renews)
            #expect(Release.Server.Command.Order.restore(nil).renews)
        }
    }
#endif
