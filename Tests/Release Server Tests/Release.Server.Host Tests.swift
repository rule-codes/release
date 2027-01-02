#if Server
    import Interface
    import Interface_Test_Support
    import Release_Server
    import Release_Test_Support
    import Testing

    @Suite
    struct `Release.Server.Host Tests` {
        @Test
        func `the host names each deployment once, and a name stays with its commit`() throws {
            let host = World().machine.host
            #expect(try Release.Server.Host.Laws.deployments(host, World.image("aa")))
            let twice = Release.Server.Host(
                answering: Interface.Replaced(host, Release.Server.Host.Deployments.self) { _ throws(Release.Server.Cause) in
                    try host.deployments().map { .init(id: "latest", commit: $0.commit, state: $0.state) }
                }
            )
            #expect(try !Release.Server.Host.Laws.deployments(twice, World.image("aa")))
            let newest = Release.Server.Host(
                answering: Interface.Replaced(host, Release.Server.Host.Deployments.self) { _ throws(Release.Server.Cause) in
                    try host.deployments().suffix(1).map { .init(id: "latest", commit: $0.commit, state: $0.state) }
                }
            )
            #expect(try !Release.Server.Host.Laws.deployments(newest, World.image("aa")))
        }
    }
#endif
