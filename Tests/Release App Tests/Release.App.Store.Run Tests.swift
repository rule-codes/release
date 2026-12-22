#if App
    import Release_App
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Store.Run Tests` {
        static func rehearsal(sandboxed: Bool = true) throws -> Rehearsal {
            try Rehearsal(.listed()) {
                $0.settings["ENABLE_APP_SANDBOX"] = "YES"
                $0.signature = .init(authority: nil, team: "TEAM000000", runtime: true, timestamped: true, entitlements: sandboxed ? ["com.apple.security.app-sandbox"] : [])
            }
        }

        @Test
        func `a store release archives each platform, and uploads only when it is published`() async throws {
            let rehearsal = try Self.rehearsal()
            let run = try rehearsal.store()
            try run.prepare()
            #expect(rehearsal.text(rehearsal.world.repository / rehearsal.app.settings) == #"{"MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "20261102"}"#)
            #expect(rehearsal.commands.contains("git tag v1.0"))
            let kept = "\(rehearsal.world.root)/home/Library/Developer/Xcode/Archives/2026-11-02/Listed 1.0 iOS.xcarchive/Products/Applications/Listed.app/Info.plist"
            #expect(rehearsal.text(rehearsal.path(kept)) != nil)
            #expect(rehearsal.logged.last == "prepared Listed 1.0 (20261102): nothing uploaded")
            #expect(rehearsal.state.withLock { $0.uploaded }.isEmpty)
            try await run.publish()
            #expect(rehearsal.commands.contains("git push -q origin main v1.0"))
            #expect(rehearsal.state.withLock { $0.uploaded } == [.macOS, .iOS])
        }

        @Test
        func `a Mac archive without the sandbox must not ship`() throws {
            let run = try Self.rehearsal(sandboxed: false).store()
            #expect(throws: Release.App.Failure("this archive must not ship:\nthe app is not sandboxed")) { try run.prepare() }
        }

        @Test
        func `publishing before every platform is prepared pushes nothing`() async throws {
            let rehearsal = try Self.rehearsal()
            let run = try rehearsal.store()
            await #expect(throws: Release.App.Failure("nothing prepared for macOS; prepare first")) { try await run.publish() }
            #expect(!rehearsal.commands.contains { $0.contains("push") })
        }

        @Test
        func `an app is sold directly or in the store`() {
            #expect(Release.App.example.store == nil)
            #expect(Release.App.listed([.iOS]).store?.platforms == [.iOS])
        }
    }
#endif
