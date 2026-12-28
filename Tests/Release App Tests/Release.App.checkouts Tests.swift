#if App
    import Release_App
    import Synchronization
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
        func `the acknowledgements and the bill of materials are written where the app keeps them`() throws {
            let rehearsal = try Rehearsal()
            let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            try rehearsal.app.write(notices, repository: rehearsal.world.repository, on: rehearsal.machine)
            let repository = rehearsal.world.repository
            #expect(rehearsal.text(repository / ("Hosts/Example/Example/Acknowledgements.txt" as Path::Path)) == notices.text)
            let bom = try #require(rehearsal.text(repository / ("Hosts/Example/sbom.cdx.json" as Path::Path)))
            #expect(bom.contains("CycloneDX"))
            #expect(notices.entries.last?.purl != nil)
            #expect(rehearsal.app.acknowledged(repository: repository, on: rehearsal.machine).failure == nil)
        }

        @Test
        func `every usual name of a licence file is read, and no other file`() throws {
            let rehearsal = try Rehearsal()
            for name in ["COPYING", "Licence.md", "license", "licenses.txt", "NOTICES", "unlicense"] {
                rehearsal.write(".build/checkouts/open/\(name)", " \(name)\n")
            }
            let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            #expect(notices.entries.first?.licenses == ["COPYING", "Licence.md", "license"])
            #expect(notices.entries.first?.notices == [])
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
            rehearsal.state.withLock { $0.manifests["repository"] = Rehearsal.manifest(of: Array(Rehearsal.products.prefix(1))) }
            #expect(
                rehearsal.app.acknowledged(repository: rehearsal.world.repository, on: rehearsal.machine).failure
                    == "Example links example, which the root package does not declare"
            )
        }

        static func said(_ app: Release.App = .proven, _ change: (Rehearsal) -> Void) throws -> Swift.String? {
            let rehearsal = try Rehearsal(app)
            change(rehearsal)
            return app.acknowledged(repository: rehearsal.world.repository, on: rehearsal.machine).failure
        }

        @Test
        func `acknowledgements that cannot be gathered say why`() throws {
            #expect(try Self.said(.listed()) { _ in } == "Listed declares no acknowledgements file")
            let listed = try Rehearsal(.listed())
            #expect(throws: Release.App.Failure("Listed declares no acknowledgements file")) {
                try listed.app.acknowledgements(repository: listed.world.repository, on: listed.machine)
            }
            #expect(try Self.said { $0.world.state.withLock { $0.sealed = "Package.resolved" } } == "Package.resolved has no pins")
            #expect(try Self.said { $0.state.withLock { $0.manifests["repository"] = "{}" } }?.hasPrefix("swift package dump-package failed in /tmp/") == true)
            let world = World()
            let said = Release.App.example.acknowledged(repository: world.repository, on: world.machine).failure
            #expect(said?.hasSuffix("Hosts/Example/Example.xcodeproj/project.xcproj has no target Example") == true)
        }

        @Test
        func `pins that cannot be read, or whose address names no folder, give no texts`() throws {
            let state = #""state":{"revision":"0123456789012345678901234567890123456789","version":"1.0.0"}"#
            for resolved in ["no pins", #"{"originHash":"x","pins":[{"identity":"thing","kind":"remoteSourceControl","location":"/",\#(state)}],"version":3}"#] {
                let rehearsal = try Rehearsal()
                rehearsal.write("Package.resolved", resolved)
                let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
                #expect(notices.entries.isEmpty)
            }
        }

        @Test
        func `the packages are resolved before their texts are read`() throws {
            let rehearsal = try Rehearsal()
            _ = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            #expect(rehearsal.commands.first == "swift package resolve")
        }

        @Test
        func `a package pinned to a branch is named in the bill of materials by its commit`() throws {
            let rehearsal = try Rehearsal()
            let commit = "0123456789012345678901234567890123456789"
            rehearsal.write("Package.resolved", Rehearsal.pins.replacing(#""version":"1.0.0""#, with: #""branch":"main""#))
            let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            #expect(notices.entries.count == 2)
            for entry in notices.entries { #expect(entry.purl.map { "\($0)" }?.contains("@\(commit)") == true) }
        }

        @Test
        func `an app of the store keeps no acknowledgements, and packages named twice make no bill of materials`() throws {
            let rehearsal = try Rehearsal()
            let notices = try rehearsal.app.acknowledgements(repository: rehearsal.world.repository, on: rehearsal.machine)
            #expect(throws: Release.App.Failure("Listed declares no acknowledgements file")) {
                try Release.App.listed().write(notices, repository: rehearsal.world.repository, on: rehearsal.machine)
            }
            let twice = Licensing.Acknowledgements(name: "Example", entries: notices.entries + notices.entries)
            let failure = #expect(throws: Release.App.Failure.self) {
                try rehearsal.app.write(twice, repository: rehearsal.world.repository, on: rehearsal.machine)
            }
            #expect(failure?.description.hasPrefix("the bill of materials of Example could not be written: ") == true)
            #expect(rehearsal.text(rehearsal.world.repository / ("Hosts/Example/sbom.cdx.json" as Path::Path)) == nil)
        }
    }
#endif
