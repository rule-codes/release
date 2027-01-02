#if Server
    import Interface
    import Interface_Test_Support
    import Release_Server
    import Release_Test_Support
    import Synchronization
    import Testing

    @Suite
    struct `Release.Server.Registry Tests` {
        let registry = Images().registry
        let tag = World.image("aa")

        @Test
        func `the image kept for a commit is the one built from it`() throws {
            #expect(try Release.Server.Registry.Laws.keeping(registry, tag, commit: World.id("c1"), without: World.id("c2")))
            let images = Images()
            let any = Release.Server.Registry(
                answering: Interface.Replaced(images.registry, Release.Server.Registry.Kept.self) { _ in images.state.withLock { $0.built.values.first } }
            )
            #expect(try !Release.Server.Registry.Laws.keeping(any, tag, commit: World.id("c1"), without: World.id("c2")))
            let forgetful = Release.Server.Registry(answering: Interface.Replaced(Images().registry, Release.Server.Registry.Build.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Registry.Laws.keeping(forgetful, tag, commit: World.id("c1"), without: World.id("c2")))
        }

        @Test
        func `the image settled last is the first healthy one, and the one before it is the next`() throws {
            #expect(try Release.Server.Registry.Laws.settling(registry, World.image("aa"), then: World.image("bb")))
            let images = Images()
            let reversed = Release.Server.Registry(
                answering: Interface.Replaced(images.registry, Release.Server.Registry.Healthy.self) { _ in images.registry.healthy().reversed() }
            )
            #expect(try !Release.Server.Registry.Laws.settling(reversed, World.image("aa"), then: World.image("bb")))
        }
    }
#endif
