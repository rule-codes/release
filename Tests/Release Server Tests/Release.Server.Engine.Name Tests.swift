#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Engine.Name Tests` {
        @Test
        func `a name Docker does not take is no name`() throws {
            #expect(Release.Server.Engine.Name(rawValue: "check-app") == (try .init("check-app")))
            #expect(Release.Server.Engine.Name(rawValue: "-app") == nil)
            #expect(Release.Server.Engine.Name(rawValue: "check_app.1") != nil)
            #expect(Release.Server.Engine.Name(rawValue: "check app") == nil)
        }
    }
#endif
