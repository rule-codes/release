#if Command
    import Git
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Source Tests` {
        @Test
        func `the pins and the manifest are those of the server's folder, and a changed file of the clone is discarded by name`() throws {
            let tools = Tools()
            let made = Tools.shell.run(
                [
                    "sh", "-ec",
                    """
                    git init -q -b main origin; cd origin; mkdir host
                    git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    echo pins > host/Package.resolved; echo manifest > host/Package.swift; git add -f .; git commit -qm one
                    """,
                ],
                in: tools.folder
            )
            try #require(made.succeeded, "\(made.error)")
            let server = try Tools.server(folder: "host", repository: "file://\(tools.folder)/origin")
            let source = Release.Server.Source.git(server, clone: try tools.path("clone"))
            let first = try source.prepare()
            #expect(source.resolved(at: first.head) == "pins\n")
            #expect(source.manifest(at: first.head) == "manifest\n")
            #expect(try source.head(of: server.repository) == first.head)
            try tools.write("clone/host/Package.swift", "changed")
            #expect(try source.prepare().discarded == ["host/Package.swift"])
            #expect(throws: Release.Server.Cause.self) { try source.head(of: .init("file://\(tools.folder)/none")) }
        }
    }
#endif
