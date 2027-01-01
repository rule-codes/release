#if App
    import File_System
    import Release_App
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @Suite
    struct `Release.App.Direct.Run Tests` {
        static func gate(_ run: Release.App.Direct.Run, _ name: Swift.String, _ stage: Release.App.Stage = .preparing) -> Swift.String? {
            run.gates(for: stage).first { $0.name == name }?.failure
        }

        @Test
        func `the notary gate says to unlock the Mac when the notary tool fails behind a locked screen`() {
            let world = World {
                $0.locked = true
                $0.notary = "Error: no Keychain password item found"
            }
            let failure = Self.gate(world.run(), "notary profile example")
            #expect(failure?.contains("unlock the Mac") == true)
            #expect(failure?.contains("no Keychain password item found") == true)
        }

        @Test
        func `the notary gate shows the notary tool's own error on an unlocked Mac`() {
            let world = World { $0.notary = "Error: no Keychain password item found" }
            #expect(Self.gate(world.run(), "notary profile example") == "Error: no Keychain password item found")
        }

        @Test
        func `the notary gate holds when the notary service answers, whatever the screen`() {
            let world = World { $0.locked = true }
            #expect(Self.gate(world.run(), "notary profile example") == nil)
        }

        @Test
        func `a later release is refused without notes, since updaters read them, and a first needs none`() {
            let world = World()
            #expect(Self.gate(world.run(), "release notes") == nil)
            world.write("<rss><item></item></rss>", world.site / ("public/example/appcast.xml" as Path::Path))
            #expect(Self.gate(world.run(), "release notes") != nil)
            #expect(Self.gate(world.run(notes: "<p>Fixed</p>"), "release notes") == nil)
        }

        @Test(.hang)
        func `the gates name what is wrong before anything changes`() async throws {
            let world = World { $0.answers["git branch --show-current"] = "feature\n" }
            let run = world.run()
            #expect(Self.gate(run, "on main") == "the branch is not main")
            #expect(Self.gate(run, "Info.plist could not be read") == nil)
            #expect(run.gates(for: .preparing).first { $0.name == Release.App.Rule.feed.rawValue }?.failure == "Info.plist could not be read")
            await #expect(throws: Release.App.Failure.self) { try await run.prepare() }
            #expect(!world.commands.contains { $0.first == "xcodebuild" || ($0.first == "git" && $0.dropFirst().first == "commit") })
        }

        @Test
        func `a release's archive goes beside the old ones and replaces the latest`() throws {
            let world = World()
            let zip = world.root / ("Example-1.0.zip" as Path::Path)
            world.write("zip", zip)
            try world.run().place(zip)
            let copies = world.commands.filter { $0.first == "ditto" }.map { $0.last ?? "" }
            #expect(copies.contains { $0.hasSuffix("public/example/Example-1.0.zip") })
            #expect(copies.contains { $0.hasSuffix("public/example/Example-latest.zip") })
        }

        static let unrelated = "only the site's files are uncommitted"

        @Test
        func `an app that holds its own site lets only the site's files be uncommitted when publishing`() {
            let dirty = World { $0.answers["git status --porcelain -- ."] = " M Sources/App.swift\n" }
            let own = dirty.run(site: dirty.repository)
            #expect(Self.gate(own, Self.unrelated, .publishing) == "uncommitted changes outside the site's files")
            #expect(Self.gate(own, Self.unrelated, .preparing) == nil)
            #expect(!dirty.run().gates(for: .publishing).contains { $0.name == Self.unrelated })
            #expect(dirty.commands.contains { $0.last == ":(exclude)Package.resolved" && $0.contains(":(exclude)public/example") })
        }

        @Test
        func `a tag that a later commit changed outside the site's files is not the prepared release`() {
            let world = World { $0.failing.insert("git diff --quiet refs/tags/v1.0 HEAD") }
            world.write("cask", world.repository / (".build/app-release/example.rb" as Path::Path))
            #expect(throws: Release.App.Failure("HEAD is not the prepared v1.0; prepare first")) {
                try world.run(site: world.repository).ship()
            }
            #expect(!world.commands.contains { $0.contains("push") })
        }

        @Test
        func `a site's paths name each file once, the notices and product page among them`() {
            let site = Release.App.Direct.example.site
            #expect(site.paths.map(\.string).contains("Sources/Example.md"))
            #expect(site.paths.map(\.string).contains("Sources/example/acknowledgements.md"))
            #expect(Swift.Set(site.paths).count == site.paths.count)
            let bare = Release.App.Direct.Site(
                url: site.url,
                downloads: site.downloads,
                pages: [site.notices],
                requirements: site.requirements,
                claims: site.claims,
                notices: site.notices
            )
            #expect(bare.paths == [site.downloads, site.notices, site.requirements, site.claims])
        }

        @Test
        func `publishing an unprepared release pushes nothing`() {
            let world = World()
            #expect(throws: Release.App.Failure.self) { try world.run().ship() }
            #expect(!world.commands.contains { $0.contains("push") })
            #expect(world.state.withLock { $0.published }.isEmpty)
        }

        static func refused(_ change: (inout World.State) -> Void = { _ in }, files: [Swift.String: Swift.String?] = [:]) throws -> [Swift.String: Swift.String] {
            let rehearsal = try Rehearsal(world: change)
            let run = try rehearsal.direct()
            for (file, text) in files { rehearsal.write(file, text ?? "") }
            let failed = run.gates(for: .preparing).compactMap { gate in gate.failure.map { (gate.name, $0) } }
            return Swift.Dictionary(uniqueKeysWithValues: failed)
        }

        @Test
        func `a project that is ready passes every gate`() throws {
            #expect(try Self.refused().isEmpty)
        }

        @Test
        func `a repository that is dirty or not pushed is refused by its own gate`() throws {
            let dirty = try Self.refused { $0.answers["git status --porcelain"] = " M file\n" }
            #expect(dirty.count == 2)
            #expect(dirty["nothing uncommitted"] == "uncommitted changes")
            #expect(dirty.first { $0.key.hasSuffix("site is clean") }?.value.hasSuffix("site is missing or dirty") == true)
            #expect(try Self.refused { $0.failing.insert("git fetch") } == ["main is pushed": "main is not origin/main"])
            #expect(try Self.refused { $0.answers["git rev-parse origin/main"] = "7654321\n" } == ["main is pushed": "main is not origin/main"])
        }

        @Test
        func `a workspace that pins packages of its own, and an Info.plist that is none, are refused`() throws {
            let refused = try Self.refused(files: [
                "Example.xcworkspace/xcshareddata/swiftpm/Package.resolved": "{}", "Hosts/Example/Info.plist": "no property list",
            ])
            #expect(
                refused[Release.App.Rule.workspaceResolved.rawValue]
                    == "Example.xcworkspace pins packages of its own, which the archive would build instead of Package.resolved's; delete xcshareddata/swiftpm/Package.resolved"
            )
            #expect(refused[Release.App.Rule.feed.rawValue] == "Info.plist could not be read")
        }

        @Test
        func `an app of the store has no direct release, and one sold directly no store release`() throws {
            let rehearsal = try Rehearsal()
            let store = try #require(Release.App.Build.of(.listed()))
            let sold = try #require(Release.App.Build.of())
            let direct = Release.App.Direct.Run(
                build: store,
                repository: rehearsal.world.repository,
                tap: "example/tap",
                publisher: .init(site: "/site", forbidden: [], build: [], deploy: [], acknowledge: "", product: { page, _ in page }),
                notes: nil,
                machine: rehearsal.machine,
                signing: rehearsal.signing,
                notarization: .init(ready: { _ in nil }, notarize: { _ in }, staple: { _ in }),
                archive: rehearsal.archive(store),
                feed: rehearsal.feed,
                cask: .init(ready: { _ in nil }, render: { _ in nil }, publish: { _ in })
            )
            #expect(direct == nil)
            let listed = Release.App.Store.Run(
                build: sold,
                repository: rehearsal.world.repository,
                machine: rehearsal.machine,
                signing: rehearsal.signing,
                archive: rehearsal.archive(sold),
                upload: .init(ready: { _ in nil }, send: { _ in })
            )
            #expect(listed == nil)
        }

        @Test
        func `an app without its command is refused, and names the command's place`() {
            let world = World()
            #expect(world.run().refusals(command: world.root / ("Example.app" as Path::Path)) == ["Contents/Helpers/example is missing"])
        }

        @Test
        func `an app whose name fits in no path still has its built copies unregistered`() throws {
            let world = World()
            world.write("", world.repository / (".build/app-release/export/Example.app/binary" as Path::Path))
            try world.run(of: .sold(named: "Ex\0ample")).unregister()
            #expect(
                world.commands == [[Release.App.Direct.Run.lsregister, "-u", "\(world.repository)/.build/app-release/export/Example.app"]]
            )
        }

        @Test
        func `an update that cannot be signed, a tap that is dirty and stale acknowledgements each have their gate`() throws {
            #expect(try Self.refused { $0.feed = "no key" } == ["update signing": "no key"])
            #expect(try Self.refused { $0.tap = "uncommitted casks" } == ["the tap is clean": "uncommitted casks"])
            let stale = "Hosts/Example/Example/Acknowledgements.txt"
            #expect(try Self.refused(files: [stale: "old"]) == ["acknowledgements are current": "\(stale) is stale; acknowledge example again"])
        }

        @Test
        func `the live appcast is asked with the site's probe`() throws {
            let site = Release.App.Direct.example.site
            let probed = Release.App.Direct.Site(
                url: site.url,
                downloads: site.downloads,
                product: site.product,
                pages: [],
                requirements: site.requirements,
                claims: site.claims,
                notices: site.notices,
                probe: "?probe=1"
            )
            #expect(probed.live == "https://example.com/example/appcast.xml?probe=1")
            #expect(probed.feed == "https://example.com/example/appcast.xml")
        }

        @Test
        func `a direct release of an app that tracks no pin file writes and commits one`() async throws {
            let rehearsal = try Rehearsal(world: { $0.failing.insert("git ls-files") })
            let run = try rehearsal.direct()
            try rehearsal.dropPins()
            try await run.prepare()
            try rehearsal.expectPinned()
        }

        @Test
        func `an app that holds its own site is published from it, with the site's files still uncommitted`() throws {
            let rehearsal = try Rehearsal(world: {
                $0.answers["git status --porcelain"] = " M Sources/Example.md\n"
                $0.answers["git status --porcelain -- ."] = ""
                $0.answers["git status --porcelain -- . :(exclude)Package.resolved"] = " M Sources/Example.md\n"
            })
            let world = rehearsal.world
            let run = try rehearsal.direct(site: world.repository)
            rehearsal.write(".build/app-release/example.rb", "cask")
            rehearsal.write("\(rehearsal.app.settings)", #"{"MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "20261102"}"#)
            #expect(Self.gate(run, Self.unrelated, .publishing) == nil)
            #expect(Self.gate(run, "nothing uncommitted", .publishing) == "uncommitted changes")
            try run.publish()
            #expect(rehearsal.commands.contains("git push -q origin main v1.0"))
            #expect(world.state.withLock { $0.published } == ["cask"])
        }
    }
#endif
