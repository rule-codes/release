#if App
    import File_System
    import Release_App
    import Synchronization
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

        @Test(.timeLimit(.minutes(1)))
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

        @Test
        func `publishing an unprepared release pushes nothing`() {
            let world = World()
            #expect(throws: Release.App.Failure.self) { try world.run().ship() }
            #expect(!world.commands.contains { $0.contains("push") })
            #expect(world.state.withLock { $0.published }.isEmpty)
        }
    }
#endif
