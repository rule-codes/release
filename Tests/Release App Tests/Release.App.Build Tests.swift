#if App
    import Plist
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Build Tests` {
        static func info(_ version: Swift.String) -> Release.App.Info {
            Release.App.Info(plist: .dictionary([("CFBundleVersion", .string(version))]))
        }

        @Test
        func `a release needs a marketing version, and its build is its day`() throws {
            #expect(Version.Tools(parsing: "1") == nil)
            #expect(Version.Tools(parsing: "1.0-beta") == nil)
            let build = try #require(Release.App.Build.of())
            #expect(build.number == "20261101")
            #expect(build.tag == "v1.0")
            #expect(build.archive == "Example-1.0.zip")
        }

        @Test
        func `a fix is versioned as its features' day and its own, and never fixes today's or later features`() {
            let fix = Release.App.Build.of(.example, "1.0.1", "2028-05-01", fixes: "2026-11-01")
            #expect(fix?.number == "20261101.20280501")
            #expect(fix?.features == .d("2026-11-01"))
            #expect(Release.App.Build.of()?.features == .d("2026-11-01"))
            #expect(Release.App.Build.of(.example, "1.0.1", "2026-11-01", fixes: "2026-11-01") == nil)
        }

        @Test
        func `a later release the same day counts on from the builds already released`() throws {
            #expect(Release.App.Build.of(.example, "1.0.1", "2026-11-03", released: ["20261102"])?.number == "20261103")
            #expect(Release.App.Build.of(.example, "1.0.1", "2026-11-03", released: ["20261103"])?.number == "20261103.1")
            #expect(Release.App.Build.of(.example, "1.0.2", "2026-11-03", released: ["20261103.1", "20261103"])?.number == "20261103.2")
            let fix = Release.App.Build.of(.example, "1.0.1", "2028-05-01", fixes: "2026-11-01", released: ["20261101", "20261101.20280501"])
            #expect(fix?.number == "20261101.20280501.1")
        }

        @Test
        func `a project's build names the day of its features, also after a fix`() {
            #expect(Release.App.Build.features(project: "\"CURRENT_PROJECT_VERSION\": \"20261101\",") == .d("2026-11-01"))
            #expect(Release.App.Build.features(project: "\"CURRENT_PROJECT_VERSION\": \"20261101.20280501\",") == .d("2026-11-01"))
            #expect(Release.App.Build.features(project: "\"CURRENT_PROJECT_VERSION\": \"1\",") == nil)
        }

        @Test
        func `a project's build number is read whole, with its count or fix day`() {
            #expect(Release.App.Build.stated(project: #""CURRENT_PROJECT_VERSION": "20261103.2","#) == "20261103.2")
            #expect(Release.App.Build.stated(project: #""CURRENT_PROJECT_VERSION": "20261101.20280501.1","#) == "20261101.20280501.1")
            #expect(Release.App.Build.stated(project: #""CURRENT_PROJECT_VERSION": "1","#) == nil)
            #expect(Release.App.Build.written(project: "CURRENT_PROJECT_VERSION = 20261105;") == "20261105")
        }

        @Test
        func `versioning sets both versions and leaves the rest`() throws {
            let build = try #require(Release.App.Build.of())
            let project = """
                "CURRENT_PROJECT_VERSION": "20261030",
                "MARKETING_VERSION": "0.9",
                "SWIFT_VERSION": "6.0",
                """
            let versioned = try #require(build.versioned(project: project))
            #expect(versioned.contains("\"CURRENT_PROJECT_VERSION\": \"20261101\""))
            #expect(versioned.contains("\"MARKETING_VERSION\": \"1.0\""))
            #expect(versioned.contains("\"SWIFT_VERSION\": \"6.0\""))
            #expect(build.versioned(project: "\"SWIFT_VERSION\": \"6.0\",") == nil)
        }

        @Test(arguments: [
            ("MARKETING_VERSION = 1.0;\nCURRENT_PROJECT_VERSION = 20261104;", "MARKETING_VERSION = 1.1;\nCURRENT_PROJECT_VERSION = 20261105;"),
            ("MARKETING_VERSION = 1.0\nCURRENT_PROJECT_VERSION = 20261104\n", "MARKETING_VERSION = 1.1\nCURRENT_PROJECT_VERSION = 20261105\n"),
        ])
        func `every form of project states the new numbers`(before: Swift.String, after: Swift.String) throws {
            let build = try #require(Release.App.Build.of(.listed(), "1.1", "2026-11-05"))
            #expect(build.versioned(project: before) == after)
        }

        @Test
        func `a correctly signed export may ship`() throws {
            let build = try #require(Release.App.Build.of())
            #expect(build.refusals(.good, info: Self.info("20261101")).isEmpty)
        }

        @Test
        func `a signing defect refuses the export`() throws {
            let build = try #require(Release.App.Build.of())
            let other = Release.App.Signing.Signature(authority: nil, team: "OTHER", runtime: true, timestamped: true, entitlements: [])
            #expect(build.refusals(other) == ["not signed by team TEAM000000"])
            let bare = Release.App.Signing.Signature(authority: nil, team: "TEAM000000", runtime: false, timestamped: false, entitlements: [])
            #expect(build.refusals(bare) == ["hardened runtime is off", "the signature has no secure timestamp"])
            #expect(build.refusals(nil) == ["it is not signed"])
        }

        @Test
        func `get-task-allow or a wrong build refuses the export`() throws {
            let build = try #require(Release.App.Build.of())
            let debuggable = Release.App.Signing.Signature(
                authority: nil,
                team: "TEAM000000",
                runtime: true,
                timestamped: true,
                entitlements: ["com.apple.security.get-task-allow"]
            )
            #expect(
                build.refusals(debuggable, info: Self.info("20261030")) == [
                    "the app carries com.apple.security.get-task-allow", "CFBundleVersion is 20261030, not 20261101",
                ]
            )
        }

        @Test
        func `the requirements say which Macs the build runs on`() {
            let silicon = Release.App.Requirements(minimum: "27.2", architectures: ["arm64"])
            #expect(silicon.json == #"{"architectures":["arm64"],"macOS":"27.2","sentence":"macOS 27.2 or later, on a Mac with Apple silicon."}"#)
            let universal = Release.App.Requirements(minimum: "27.2", architectures: ["x86_64", "arm64"])
            #expect(universal.sentence == "macOS 27.2 or later. Tested on Apple silicon.")
        }

        @Test
        func `a build whose Info.plist lacks its numbers is refused, and says which are missing`() throws {
            let build = try #require(Release.App.Build.of(.listed()))
            let empty = Release.App.Info(plist: .dictionary([]))
            #expect(build.refusals(.good, info: nil) == ["CFBundleVersion is missing, not 20261101"])
            #expect(
                build.refusals(store: empty) == [
                    "CFBundleIdentifier is missing, not com.example.listed", "CFBundleVersion is missing, not 20261101",
                    "CFBundleShortVersionString is missing, not 1.0",
                ]
            )
        }

        @Test
        func `only builds of the same day, with a count of at most seven digits, count on`() {
            func number(_ released: Swift.String...) -> Swift.String? { Release.App.Build.of(.example, "1.0", "2026-11-03", released: released)?.number }
            #expect(number("20261103.9999999") == "20261103.10000000")
            #expect(number("20261103.10000000") == "20261103")
            #expect(number("20261103.0", "20261103.01", "20261103.x", "20261103.", "20261103.1.1", "202611031") == "20261103")
        }
    }
#endif
