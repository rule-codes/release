#if Command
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
    }
#endif
