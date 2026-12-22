#if Command
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Command.Order Tests` {
        @Test
        func `a founder release and a rollback start at once, without an update of the command`() {
            #expect(!Release.Server.Command.Order.release(.founder(newest: [])).renews)
            #expect(!Release.Server.Command.Order.rollback.renews)
            #expect(Release.Server.Command.Order.release(.normal).renews)
            #expect(Release.Server.Command.Order.update.renews)
        }
    }
#endif
