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
            rehearsal.world.state.withLock { _ = $0.failing.insert("git ls-files") }
            #expect(throws: Release.App.Failure("refused:\nPackage.resolved is committed: Package.resolved is not tracked")) { try run.publish() }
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
    }
#endif
