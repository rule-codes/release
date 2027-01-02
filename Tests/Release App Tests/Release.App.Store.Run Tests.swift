#if App
    import File_System_Interface
    import File_System
    import Process_Interface
    import Process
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

        @Test
        func `a store release is refused by its gates, without version numbers, and without a key`() async throws {
            let closed = try Rehearsal(.listed()) { $0.settings["ENABLE_APP_SANDBOX"] = "NO" }.store()
            #expect(throws: Release.App.Failure("refused:\nApp Sandbox matches the distribution: ENABLE_APP_SANDBOX is NO, its distribution says YES")) {
                try closed.prepare()
            }
            let unversioned = try Self.rehearsal()
            unversioned.write("Hosts/Listed/Listed.xcodeproj/project.xcproj", "{}")
            let run = try unversioned.store()
            #expect(throws: Release.App.Failure("Hosts/Listed/Listed.xcodeproj/project.xcproj has no MARKETING_VERSION or CURRENT_PROJECT_VERSION")) {
                try run.prepare()
            }
            unversioned.state.withLock { $0.upload = "no key" }
            await #expect(throws: Release.App.Failure("refused:\nApp Store Connect key: no key")) { try await run.publish() }
        }

        @Test
        func `a store release is published only from the commit it was prepared at`() async throws {
            let rehearsal = try Self.rehearsal()
            rehearsal.world.state.withLock { $0.answers["git tag --points-at HEAD"] = "v0.9\n" }
            let run = try rehearsal.store()
            await #expect(throws: Release.App.Failure("HEAD is not the prepared v1.0; prepare first")) { try await run.publish() }
        }

        @Test
        func `a store release takes its steps in this order`() async throws {
            let rehearsal = try Self.rehearsal()
            rehearsal.write(".build/app-release/old", "")
            rehearsal.state.withLock { $0.changes["git tag v1.0"] = [("repository/.build/app-release/DerivedData/module", "")] }
            let run = try rehearsal.store()
            try run.prepare()
            let steps = rehearsal.journal(from: "say versioning")
            let unregistered = "run \(Release.App.Direct.Run.lsregister) -u "
            #expect(
                steps.filter { !$0.hasPrefix(unregistered) } == [
                    "say versioning 1.0 (20261102)",
                    "write ~/repository/Hosts/Listed/Listed.xcodeproj/project.xcproj",
                    "say testing",
                    "run swift test in ~/repository",
                    "run git add --force Package.resolved in ~/repository",
                    "run git commit -qam Listed 1.0, released 2026-11-02 in ~/repository",
                    "delete ~/repository/.build/app-release",
                    "run mkdir -p ~/repository/.build/app-release",
                    "say archiving for macOS",
                    "archive ~/repository/Listed.xcworkspace Listed macOS TEAM000000 ~/repository/.build/app-release/DerivedData to ~/repository/.build/app-release/Listed-macOS.xcarchive",
                    "say exporting for macOS",
                    "export ~/repository/.build/app-release/Listed-macOS.xcarchive as appStore(team: \"TEAM000000\") to ~/repository/.build/app-release/export-macOS",
                    "run ditto ~/repository/.build/app-release/Listed-macOS.xcarchive ~/home/Library/Developer/Xcode/Archives/2026-11-02/Listed 1.0 macOS.xcarchive",
                    "say archiving for iOS",
                    "archive ~/repository/Listed.xcworkspace Listed iOS TEAM000000 ~/repository/.build/app-release/DerivedData to ~/repository/.build/app-release/Listed-iOS.xcarchive",
                    "say exporting for iOS",
                    "export ~/repository/.build/app-release/Listed-iOS.xcarchive as appStore(team: \"TEAM000000\") to ~/repository/.build/app-release/export-iOS",
                    "run ditto ~/repository/.build/app-release/Listed-iOS.xcarchive ~/home/Library/Developer/Xcode/Archives/2026-11-02/Listed 1.0 iOS.xcarchive",
                    "run git tag v1.0 in ~/repository",
                    "say prepared Listed 1.0 (20261102): nothing uploaded",
                    "delete ~/repository/.build/app-release/DerivedData",
                ]
            )
            #expect(
                steps.filter { $0.hasPrefix(unregistered) }.map { $0.dropFirst(unregistered.count) }.sorted() == [
                    "~/repository/.build/app-release/Listed-iOS.xcarchive/Products/Applications/Listed.app",
                    "~/repository/.build/app-release/Listed-macOS.xcarchive/Products/Applications/Listed.app",
                    "~/repository/.build/app-release/export-iOS/Listed.app",
                    "~/repository/.build/app-release/export-macOS/Listed.app",
                ]
            )
            rehearsal.world.state.withLock { $0.journal = [] }
            try await run.publish()
            #expect(
                rehearsal.journal(from: "") == [
                    "run git tag --points-at HEAD in ~/repository",
                    "say pushing v1.0",
                    "run git push -q origin main v1.0 in ~/repository",
                    "say uploading for macOS",
                    "upload ~/repository/.build/app-release/Listed-macOS.xcarchive for macOS",
                    "say uploading for iOS",
                    "upload ~/repository/.build/app-release/Listed-iOS.xcarchive for iOS",
                    "say uploaded Listed 1.0 (20261102)",
                ]
            )
        }

        @Test
        func `an iPhone archive needs no sandbox`() throws {
            let rehearsal = try Rehearsal(.listed([.iOS]))
            try rehearsal.store().prepare()
            #expect(rehearsal.commands.contains("git tag v1.0"))
        }

        @Test
        func `a store release of an app that tracks no pin file writes and commits one`() throws {
            let rehearsal = try Self.rehearsal()
            let run = try rehearsal.store()
            try rehearsal.dropPins()
            try run.prepare()
            try rehearsal.expectPinned()
        }

        @Test
        func `in a real repository an untracked pin file is not uncommitted work`() throws {
            let rehearsal = try Rehearsal(.listed())
            let repository = rehearsal.world.repository
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            #expect(program.run(["git", "init", "-q", "-b", "main"], in: repository).succeeded)
            rehearsal.write(".gitignore", ".build/\n")
            #expect(program.run(["git", "add", "--", ".", ":(exclude)Package.resolved"], in: repository).succeeded)
            let identity = ["-c", "user.name=test", "-c", "user.email=test@example.com"]
            #expect(program.run(["git"] + identity + ["commit", "-qm", "app"], in: repository).succeeded)
            let machine = Release.App.Machine(
                running: .spawn,
                path: ["/usr/bin", "/bin"],
                reading: .system,
                writing: .system,
                project: .init(settings: { _ in nil }, products: { _ in nil }),
                locked: { false },
                home: rehearsal.world.root / ("home" as Path::Path),
                temporary: rehearsal.world.root / ("temporary" as Path::Path),
                now: rehearsal.world.machine.now,
                log: { _ in }
            )
            let build = try rehearsal.build
            let run = try #require(
                Release.App.Store.Run(
                    build: build,
                    repository: repository,
                    machine: machine,
                    signing: rehearsal.signing,
                    archive: rehearsal.archive(build),
                    upload: .init(ready: { _ in nil }, send: { _ in })
                )
            )
            let uncommitted = try #require(run.gates().first { $0.name == "nothing uncommitted" })
            #expect(uncommitted.failure == nil)
            #expect(!run.gates().contains { $0.name.contains("Package.resolved is") })
            rehearsal.write("stray", "stray")
            #expect(run.gates().first { $0.name == "nothing uncommitted" }?.failure == "uncommitted changes")
        }
    }
#endif
