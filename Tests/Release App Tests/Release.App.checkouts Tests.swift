#if App
    import Release_App
    import Testing

    @Suite
    struct `Release.App.checkouts Tests` {
        @Test
        func `the acknowledgements hold the texts of each package the app links, and its own packages stand apart`() throws {
            let rehearsal = try Rehearsal()
            let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            #expect(notices.entries.map(\.identity) == ["open", "thing"])
            #expect(notices.entries.last?.licenses == ["Permission is hereby granted, free of charge, to everyone."])
            #expect(notices.entries.last?.notices == ["The notice of thing."])
        }

        @Test
        func `a package without a licence and without a reason is a failure`() throws {
            let rehearsal = try Rehearsal(.example)
            let said = rehearsal.app.acknowledged(repository: rehearsal.world.repository, on: rehearsal.machine).failure
            #expect(said?.contains("own") == true)
            #expect(said?.contains("open") == true)
        }

        @Test
        func `acknowledgements that differ from the file are stale`() throws {
            let rehearsal = try Rehearsal()
            #expect(
                rehearsal.app.acknowledged(repository: rehearsal.world.repository, on: rehearsal.machine).failure
                    == "Hosts/Example/Example/Acknowledgements.txt is stale; acknowledge example again"
            )
        }

        @Test
        func `a product that the root package does not declare is named`() throws {
            let rehearsal = try Rehearsal()
            rehearsal.write("Package.swift", Rehearsal.manifest.replacing(#", .executable(name: "example", targets: ["example"])"#, with: ""))
            #expect(
                rehearsal.app.acknowledged(repository: rehearsal.world.repository, on: rehearsal.machine).failure
                    == "Example links example, which the root package does not declare"
            )
        }
    }
#endif
