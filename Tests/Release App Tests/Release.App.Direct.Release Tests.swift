#if App
    import File_System
    import File_System_Interface
    import Release_App
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Direct.Release Tests` {
        @Test
        func `a release is versioned, proven, notarized and offered, and nothing is pushed before it is published`() async throws {
            let rehearsal = try Rehearsal()
            let archives = "\(rehearsal.world.root)/home/Library/Developer/Xcode"
            rehearsal.world.write("", rehearsal.path("\(archives)/DerivedData/Example-abc/Build/Intermediates.noindex/ArchiveIntermediates/Example.app/binary"))
            rehearsal.world.write("<item>0.9</item>", rehearsal.world.site / ("public/example/appcast.xml" as Path::Path))
            let run = try rehearsal.direct()
            #expect(run.build.number == "20261102")
            try await run.prepare()

            let repository = rehearsal.world.repository
            let site = rehearsal.world.site
            #expect(rehearsal.text(repository / rehearsal.app.settings) == #"{"MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "20261102"}"#)
            #expect(
                rehearsal.text(site / ("public/example/appcast.xml" as Path::Path))
                    == "<item>0.9</item><item>1.0 https://example.com/example/Example-1.0.zip?ref=update signature</item>"
            )
            #expect(rehearsal.text(site / ("public/example/Example-latest.zip" as Path::Path)) == "zip")
            #expect(rehearsal.text(site / ("Sources/example/claims.toml" as Path::Path)) == Rehearsal.claims)
            #expect(
                rehearsal.text(site / ("Sources/example/requirements.json" as Path::Path))
                    == #"{"architectures":["arm64","x86_64"],"macOS":"15.0","sentence":"macOS 15.0 or later. Tested on Apple silicon."}"# + "\n"
            )
            #expect(rehearsal.text(repository / (".build/app-release/example.rb" as Path::Path)) == "1.0 15.0")
            #expect(rehearsal.logged.contains("claim limit: names-it: only on a Mac"))
            #expect(rehearsal.logged.contains("checking that 0.9 (20261001) is offered 20261102"))
            #expect(rehearsal.state.withLock { $0.signed }.map { $0.hasSuffix("Contents/Helpers/example") } == [true, false])
            #expect(rehearsal.commands.contains { $0.hasPrefix(Release.App.Direct.Run.lsregister) && $0.contains("ArchiveIntermediates/Example.app") })
            #expect(!rehearsal.commands.contains { $0.contains("push") })

            try run.publish()
            #expect(rehearsal.commands.contains("git push -q origin main v1.0"))
            #expect(rehearsal.commands.contains("git commit -qm Example 1.0"))
            #expect(rehearsal.commands.filter { $0 == "deploy" }.count == 1)
            #expect(rehearsal.text(site / ("Sources/Example.md" as Path::Path)) == "the product 1.0")
            #expect(rehearsal.text(site / ("Sources/index.md" as Path::Path)) == "the index")
            #expect(rehearsal.world.state.withLock { $0.published } == ["1.0 15.0"])
        }

        @Test
        func `an app whose settings are an xcconfig is versioned there, and released the same way`() async throws {
            let rehearsal = try Rehearsal(.proven(settings: "Config/Example.xcconfig"))
            let run = try rehearsal.direct()
            try await run.prepare()
            let settings = Release.App.Project.configuration(try #require(rehearsal.text(rehearsal.world.repository / rehearsal.app.settings)))
            #expect(settings["MARKETING_VERSION"] == "1.0")
            #expect(settings["CURRENT_PROJECT_VERSION"] == "20261102")
            try run.publish()
            #expect(rehearsal.world.state.withLock { $0.published } == ["1.0 15.0"])
        }

        static func refusal(_ rehearsal: Rehearsal, forbidden: [Swift.String] = []) async throws -> Swift.String? {
            let run = try rehearsal.direct(forbidden: forbidden)
            do throws(Release.App.Failure) { try await run.prepare() } catch { return error.description }
            return nil
        }

        @Test
        func `an export that holds what the publisher forbids, or is signed wrongly, is not notarized`() async throws {
            let forbidden = try Rehearsal { $0.shipped = "a debug-key inside" }
            let said = try await Self.refusal(forbidden, forbidden: ["debug-key"])
            #expect(said == "the exported app must not ship:\nExample contains debug-key")
            let unsigned = try Rehearsal { $0.signature = .init(authority: Release.App.Signing.Signature.good.authority, team: "OTHER", runtime: true, timestamped: true, entitlements: []) }
            #expect(
                try await Self.refusal(unsigned)
                    == "the exported app must not ship:\nnot signed by team TEAM000000\nContents/Helpers/example: not signed by team TEAM000000"
            )
            #expect(!unsigned.commands.contains { $0.hasPrefix("ditto -c") })
        }

        @Test
        func `a claim whose test failed stops the release before its commit`() async throws {
            let rehearsal = try Rehearsal { $0.symbol = "fail" }
            #expect(try await Self.refusal(rehearsal) == "a public claim is not proven:\nnames-it: Report Tests/names it: did not pass")
            #expect(!rehearsal.commands.contains { $0.hasPrefix("git commit") })
        }

        @Test
        func `tests that report nothing, or a proving package that is not there, prove no claim`() async throws {
            let silent = try Rehearsal { $0.symbol = "" }
            #expect(try await Self.refusal(silent)?.contains("swift test reported no tests") == true)
            let unproven = try Rehearsal(world: { $0.failing.insert("cp -c") })
            #expect(try await Self.refusal(unproven)?.hasPrefix("swift test failed") == true)
        }

        @Test
        func `an update that the version before does not take stops the release`() async throws {
            let rehearsal = try Rehearsal(world: { $0.failing.insert("swift test --filter") })
            rehearsal.world.write("<item>0.9</item>", rehearsal.world.site / ("public/example/appcast.xml" as Path::Path))
            #expect(try await Self.refusal(rehearsal)?.hasPrefix("Example 0.9 would not be offered build 20261102") == true)
        }

        @Test
        func `a site that does not show the new appcast after its deploy publishes no cask`() async throws {
            let rehearsal = try Rehearsal { $0.live = false }
            let run = try rehearsal.direct()
            try await run.prepare()
            #expect(throws: Release.App.Failure("the live appcast lacks 20261102")) { try run.publish() }
            #expect(rehearsal.world.state.withLock { $0.published }.isEmpty)
        }

        @Test(arguments: [
            ("Hosts/Example/Example.xcodeproj/project.xcproj", "could not read "),
            ("app-release/Example-1.0.zip", "could not read "),
            ("Contents/MacOS/Example", "the exported app must not ship:\nExample could not be read"),
            ("claims.jsonl", "a public claim is not proven:\nswift test reported no tests"),
        ])
        func `a file that cannot be read stops the release`(_ file: Swift.String, says: Swift.String) async throws {
            let rehearsal = try Rehearsal()
            let run = try rehearsal.direct()
            rehearsal.world.state.withLock { $0.sealed = file }
            let error = await #expect(throws: Release.App.Failure.self) { try await run.prepare() }
            #expect(error?.description.hasPrefix(says) == true, "\(error?.description ?? "")")
            rehearsal.world.state.withLock { $0.sealed = nil }
        }

        @Test
        func `a release stops where a step gives nothing, and says which`() async throws {
            let unnamed = try Rehearsal { $0.cask = nil }
            #expect(try await Self.refusal(unnamed) == "the tap has no name for macOS 15.0")
            let unsigned = try Rehearsal { $0.signature = .init(authority: nil, team: "TEAM000000", runtime: true, timestamped: true, entitlements: []) }
            #expect(try await Self.refusal(unsigned) == "the exported app has no signing identity")
            let lost = try Rehearsal { $0.changes["git tag"] = [("repository/Package.resolved", nil)] }
            #expect(try await Self.refusal(lost) == "the acknowledgements could not be gathered")
            let addressed = try Rehearsal(.sold(updates: " a"))
            #expect(try await Self.refusal(addressed) == "the update address https://example.com/example/Example-1.0.zip a is not a URI")
        }

        @Test
        func `a project without version numbers is left as it is`() async throws {
            let rehearsal = try Rehearsal()
            rehearsal.write("Hosts/Example/Example.xcodeproj/project.xcproj", "{}")
            #expect(
                try await Self.refusal(rehearsal)?.hasSuffix("project.xcproj has no MARKETING_VERSION, CURRENT_PROJECT_VERSION or MACOSX_DEPLOYMENT_TARGET") == true
            )
            #expect(rehearsal.text(rehearsal.world.repository / rehearsal.app.settings) == "{}")
        }

        @Test
        func `a command that fails, or a file that cannot be written, stops the release and is named`() async throws {
            let failed = try Rehearsal(world: { $0.failing.insert("lipo -archs") })
            #expect(try await Self.refusal(failed)?.hasPrefix("lipo -archs /tmp/") == true)
            let blocked = try Rehearsal()
            blocked.world.write("a file", blocked.world.site / ("Sources/example" as Path::Path))
            let said = try await Self.refusal(blocked)
            #expect(said?.hasPrefix("could not write ") == true)
            #expect(said?.contains("Sources/example/acknowledgements.md: ") == true)
        }

        @Test
        func `claims that have no folder to be proven in are not proven`() async throws {
            let rehearsal = try Rehearsal()
            let folder = "mkdir -p \(rehearsal.world.root)/temporary/app-release-claims"
            rehearsal.world.state.withLock { _ = $0.failing.insert(folder) }
            #expect(try await Self.refusal(rehearsal)?.hasPrefix("a public claim is not proven:\n\(folder)") == true)
        }

        @Test
        func `a release is published only from the commit it was prepared at, and past its gates`() async throws {
            let rehearsal = try Rehearsal()
            let run = try rehearsal.direct()
            try await run.prepare()
            rehearsal.world.state.withLock { $0.answers["git tag --points-at HEAD"] = "v0.9\nv1.0.1\n" }
            #expect(throws: Release.App.Failure("HEAD is not the prepared v1.0; prepare first")) { try run.publish() }
            rehearsal.world.state.withLock { $0.answers["git status --porcelain"] = " M file\n" }
            #expect(throws: Release.App.Failure.self) { try run.publish() }
            #expect(!rehearsal.commands.contains { $0.contains("push") })
        }

        @Test
        func `a site that changed nothing is not committed again`() async throws {
            let rehearsal = try Rehearsal(world: { $0.failing = [] })
            let run = try rehearsal.direct()
            try await run.prepare()
            try run.publish()
            #expect(!rehearsal.commands.contains { $0.hasPrefix("git commit -qm") })
            #expect(rehearsal.world.state.withLock { $0.published } == ["1.0 15.0"])
        }

        @Test
        func `a release takes its steps in this order`() async throws {
            let rehearsal = try Rehearsal()
            rehearsal.world.write("<item>0.9</item>", rehearsal.world.site / ("public/example/appcast.xml" as Path::Path))
            rehearsal.world.write("old", rehearsal.world.site / ("public/example/Example-latest.zip" as Path::Path))
            rehearsal.write(".build/app-release/old", "")
            let run = try rehearsal.direct()
            try await run.prepare()
            let steps = rehearsal.journal(from: "say checking")
            let unregistered = "run \(Release.App.Direct.Run.lsregister) -u "
            #expect(
                steps.filter { !$0.hasPrefix(unregistered) } == [
                    "say checking that 0.9 (20261001) is offered 20261102",
                    "run mkdir -p ~/temporary/app-release-upgrade-1793577600-0",
                    "run mkdir -p ~/temporary/app-release-upgrade-1793577600-0/code",
                    "run git archive --format=tar -o ~/temporary/app-release-upgrade-1793577600-0/code.tar v0.9 in ~/repository",
                    "run tar -xf ~/temporary/app-release-upgrade-1793577600-0/code.tar -C ~/temporary/app-release-upgrade-1793577600-0/code",
                    "run cp -c -R .build ~/temporary/app-release-upgrade-1793577600-0/code/.build in ~/repository",
                    "write ~/temporary/app-release-upgrade-1793577600-0/code/Tests/Example Tests/Upgrade Path Tests.swift",
                    "run swift test --filter Upgrade Path Tests in ~/temporary/app-release-upgrade-1793577600-0/code",
                    "delete ~/temporary/app-release-upgrade-1793577600-0",
                    "say versioning 1.0 (20261102)",
                    "write ~/repository/Hosts/Example/Example.xcodeproj/project.xcproj",
                    "say testing",
                    "run mkdir -p ~/temporary/app-release-claims-1793577600-0",
                    "run swift test --event-stream-output-path ~/temporary/app-release-claims-1793577600-0/claims.jsonl in ~/repository",
                    "run cp -c -R ~/repository/.build/checkouts/thing ~/temporary/app-release-claims-1793577600-0/proof-0",
                    "run swift test --event-stream-output-path ~/temporary/app-release-claims-1793577600-0/proof-0.jsonl in ~/temporary/app-release-claims-1793577600-0/proof-0",
                    "delete ~/temporary/app-release-claims-1793577600-0",
                    "say claim limit: names-it: only on a Mac",
                    "say A pass means the named tests ran and passed, not that they prove the wording: that is read from their assertions.",
                    "run git add --force Package.resolved in ~/repository",
                    "run git commit -qam Example 1.0, released 2026-11-02 in ~/repository",
                    "say archiving",
                    "delete ~/repository/.build/app-release",
                    "run mkdir -p ~/repository/.build/app-release",
                    "archive ~/repository/Example.xcworkspace Example - - - to ~/repository/.build/app-release/Example.xcarchive",
                    "export ~/repository/.build/app-release/Example.xcarchive as developerID to ~/repository/.build/app-release/export",
                    "say adding the command example",
                    "run swift build -c release --product example in ~/repository",
                    "run swift build -c release --show-bin-path in ~/repository",
                    "run mkdir -p ~/repository/.build/app-release/export/Example.app/Contents/Helpers",
                    "run ditto ~/bin/example ~/repository/.build/app-release/export/Example.app/Contents/Helpers/example",
                    "sign ~/repository/.build/app-release/export/Example.app/Contents/Helpers/example keeping nothing",
                    "sign ~/repository/.build/app-release/export/Example.app keeping bundle",
                    "run lipo -archs ~/repository/.build/app-release/export/Example.app/Contents/MacOS/Example",
                    "say notarizing",
                    "run ditto -c -k --keepParent ~/repository/.build/app-release/export/Example.app ~/repository/.build/app-release/Example-1.0.zip",
                    "notarize ~/repository/.build/app-release/Example-1.0.zip",
                    "staple ~/repository/.build/app-release/export/Example.app",
                    "delete ~/repository/.build/app-release/Example-1.0.zip",
                    "run ditto -c -k --keepParent ~/repository/.build/app-release/export/Example.app ~/repository/.build/app-release/Example-1.0.zip",
                    "assess ~/repository/.build/app-release/export/Example.app",
                    "run ditto ~/repository/.build/app-release/Example.xcarchive ~/home/Library/Developer/Xcode/Archives/2026-11-02/Example 1.0.xcarchive",
                    "run git tag v1.0 in ~/repository",
                    "say signing the update",
                    "sign the update ~/repository/.build/app-release/Example-1.0.zip",
                    "run mkdir -p ~/site/public/example",
                    "run ditto ~/repository/.build/app-release/Example-1.0.zip ~/site/public/example/Example-1.0.zip",
                    "delete ~/site/public/example/Example-latest.zip",
                    "run ditto ~/repository/.build/app-release/Example-1.0.zip ~/site/public/example/Example-latest.zip",
                    "run swift package resolve in ~/repository",
                    "run package dump-package in ~/repository",
                    "run package dump-package in ~/repository/.build/checkouts/thing",
                    "run package dump-package in ~/repository/.build/checkouts/own",
                    "run package dump-package in ~/repository/.build/checkouts/open",
                    "write ~/site/Sources/example/acknowledgements.md",
                    "write ~/site/Sources/example/requirements.json",
                    "write ~/site/Sources/example/claims.toml",
                    "write ~/site/public/example/appcast.xml",
                    "sign the feed ~/site/public/example/appcast.xml",
                    "write ~/repository/.build/app-release/example.rb",
                    "say building ~/site",
                    "run make in ~/site",
                    "say prepared Example 1.0 (20261102): notarized, in the appcast, cask written",
                ]
            )
            #expect(
                steps.filter { $0.hasPrefix(unregistered) }.map { $0.dropFirst(unregistered.count) }.sorted() == [
                    "~/home/Library/Developer/Xcode/Archives/2026-11-02/Example 1.0.xcarchive/Products/Applications/Example.app",
                    "~/repository/.build/app-release/Example.xcarchive/Products/Applications/Example.app",
                    "~/repository/.build/app-release/export/Example.app",
                ]
            )
            rehearsal.world.state.withLock { $0.journal = [] }
            try run.publish()
            #expect(
                rehearsal.journal(from: "say building") == [
                    "say building ~/site",
                    "run make in ~/site",
                    "say pushing v1.0",
                    "run git push -q origin main v1.0 in ~/repository",
                    "say publishing ~/site",
                    "write ~/site/Sources/Example.md",
                    "write ~/site/Sources/index.md",
                    "run git add public/example in ~/site",
                    "run git add Sources/index.md in ~/site",
                    "run git add Sources/Example.md in ~/site",
                    "run git add Sources/example/requirements.json in ~/site",
                    "run git add Sources/example/claims.toml in ~/site",
                    "run git add Sources/example/acknowledgements.md in ~/site",
                    "run git diff --cached --quiet in ~/site",
                    "run git commit -qm Example 1.0 in ~/site",
                    "run git push -q in ~/site",
                    "run curl -fsS https://example.com/example/appcast.xml",
                    "run deploy in ~/site",
                    "run curl -fsS https://example.com/example/appcast.xml",
                    "say publishing the cask",
                    "publish the cask example",
                    "say published Example 1.0",
                ]
            )
        }
    }
#endif
