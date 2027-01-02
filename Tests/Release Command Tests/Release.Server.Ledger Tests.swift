#if Command
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Ledger Tests` {
        @Test
        func `the commit of an image is the one noted last for it, and none for an image never noted`() throws {
            let tools = Tools()
            let ledger = Release.Server.Ledger.file(try tools.path("product.images"))
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product@\(Tools.digest)")
            let other = try OCI.Distribution.Reference("ghcr.io/owner/product:one")
            #expect(ledger.commit(of: image) == nil)
            let first = try #require(Release.Server.Command.object(Swift.String(repeating: "a1", count: 20)))
            let second = try #require(Release.Server.Command.object(Swift.String(repeating: "b2", count: 20)))
            try ledger.keep(image, commit: first)
            try ledger.keep(image, commit: second)
            #expect(ledger.commit(of: image) == second)
            #expect(ledger.commit(of: other) == nil)
        }

        @Test
        func `a ledger names the commit kept last for an image, or none for any`() throws {
            let tools = Tools()
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product@\(Tools.digest)")
            let other = try OCI.Distribution.Reference("ghcr.io/owner/product:one")
            let first = try Git.Object.ID(Swift.String(repeating: "a1", count: 20))
            let second = try Git.Object.ID(Swift.String(repeating: "b2", count: 20))
            func holds(_ ledger: Release.Server.Ledger) throws -> Swift.Bool {
                try Release.Server.Ledger.Laws.latest(ledger, image, without: other, first, then: second)
            }
            #expect(try holds(.file(try tools.path("product.images"))))
            #expect(try holds(.unknown))
            let kept = Release.Server.Ledger.file(try tools.path("first.images"))
            let stale = Release.Server.Ledger(
                answering: Interface.Replaced(kept, Release.Server.Ledger.Keep.self) { input throws(Release.Server.Cause) in
                    if kept.commit(of: input.image) == nil { try kept.keep(input.image, commit: input.commit) }
                }
            )
            #expect(try !holds(stale))
            let noted = Release.Server.Ledger.file(try tools.path("any.images"))
            let any = Release.Server.Ledger(
                answering: Interface.Replaced(noted, Release.Server.Ledger.Commit.self) { _ in noted.commit(of: image) }
            )
            #expect(try !holds(any))
        }
    }
#endif
