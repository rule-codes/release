#if Command
    import Process
    import Testing
    import Time
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Vault.Shelf Tests` {
        let tools = Tools()

        @Test
        func `a second backup of one second is refused`() throws {
            let shelf = Release.Server.Vault.Shelf(folder: tools.folder, product: "product")
            let made = Time.Instant(secondsSinceUnixEpoch: 7)
            try shelf.enter(made)
            let file = try shelf.file(made)
            #expect(throws: Release.Server.Cause("a backup of this second is made already: \(file)")) { try shelf.enter(made) }
            try tools.write("product-8.dump", "")
            #expect(throws: Release.Server.Cause.self) { try shelf.enter(.init(secondsSinceUnixEpoch: 8)) }
        }

        @Test
        func `a product whose name holds a folder has no dump file`() {
            let shelf = Release.Server.Vault.Shelf(folder: "/backup", product: "a/b")
            #expect(throws: Release.Server.Cause("a/b-7.dump is no name of a file in /backup")) { try shelf.file(.init(secondsSinceUnixEpoch: 7)) }
        }

        @Test
        func `a list that cannot be written stops the backup, and stops no older one from being removed`() throws {
            let shelf = Release.Server.Vault.Shelf(folder: try tools.path("none"), product: "product")
            let cause = #expect(throws: Release.Server.Cause.self) { try shelf.enter(.init(secondsSinceUnixEpoch: 7)) }
            #expect(cause?.text.hasPrefix("\(tools.folder)/none/made was not written: ") == true)
            shelf.prune(keeping: 7, at: .init(secondsSinceUnixEpoch: 7))
        }

        @Test
        func `a dump that is being made is kept for a day`() throws {
            let shelf = Release.Server.Vault.Shelf(folder: tools.folder, product: "product")
            for second in [100, 101] { try tools.write("product-\(second).dump.part", "") }
            try tools.write("made", "100\n101\n")
            shelf.prune(keeping: 7, at: .init(secondsSinceUnixEpoch: 100 + 86_400))
            #expect(try tools.text("made") == "101\n")
            #expect(try tools.text("product-100.dump.part") == nil)
            #expect(try tools.text("product-101.dump.part") != nil)
        }

        @Test
        func `older backups that cannot be removed are said`() async throws {
            let ended = await #expect(processExitsWith: .exitCode(0), observing: [\.standardOutputContent]) {
                Release.Server.Vault.Shelf(folder: "/no/such/folder", product: "product").prune(keeping: 7, at: .init(secondsSinceUnixEpoch: 7))
                Release.Server.Command.end(0, nil, .init(file: nil))
            }
            let shown = Swift.String(decoding: try #require(ended).standardOutputContent, as: UTF8.self)
            #expect(shown.contains("the older backups in /no/such/folder were not removed: /no/such/folder/made was not written: "))
        }
    }
#endif
