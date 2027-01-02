#if Server
    import Interface
    import Interface_Test_Support
    import Release_Server
    import Release_Test_Support
    import Testing

    @Suite
    struct `Release.Server.Engine Tests` {
        let engine = Containers().engine

        var container: Release.Server.Container {
            get throws { .init(name: try .init("check-app"), image: World.image("aa"), network: try .init("check")) }
        }

        @Test
        func `a container runs from its start to its removal, and its name can be used again`() throws {
            #expect(try Release.Server.Engine.Laws.lifetime(engine, container))
            let idle = Release.Server.Engine(answering: Interface.Replaced(engine, Release.Server.Engine.Start.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Engine.Laws.lifetime(idle, container))
            let busy = Release.Server.Engine(answering: Interface.Replaced(engine, Release.Server.Engine.State.self) { _ in .running })
            #expect(try !Release.Server.Engine.Laws.lifetime(busy, container))
            let left = Release.Server.Engine(answering: Interface.Replaced(Containers().engine, Release.Server.Engine.Remove.self) { _ in })
            #expect(try !Release.Server.Engine.Laws.lifetime(left, container))
        }

        @Test
        func `a program runs in a container that runs, and in none that was removed`() throws {
            #expect(try Release.Server.Engine.Laws.execution(engine, ["true"], in: container))
            let deaf = Release.Server.Engine(answering: Interface.Replaced(engine, Release.Server.Engine.Execute.self) { _ throws(Release.Server.Cause) in "" })
            #expect(try !Release.Server.Engine.Laws.execution(deaf, ["true"], in: container))
        }
    }
#endif
