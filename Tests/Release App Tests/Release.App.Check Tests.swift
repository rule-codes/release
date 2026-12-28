#if App
    import Plist
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Check Tests` {
        static let plist: [(Swift.String, Plist)] = [
            ("SUFeedURL", .string("https://example.com/example/appcast.xml")),
            ("SUPublicEDKey", .string("7JL5My8Y4CjcUcBWyalA5OdH92bUbTCwg3AGGkll/44=")),
            ("SURequireSignedFeed", true),
            ("SUVerifyUpdateBeforeExtraction", true),
        ]

        static let settings = [
            "DEVELOPMENT_TEAM": "TEAM000000",
            "ENABLE_APP_SANDBOX": "NO",
            "ENABLE_HARDENED_RUNTIME": "YES",
            "MACOSX_DEPLOYMENT_TARGET": "27.0",
        ]

        static func facts(
            plist: [(Swift.String, Plist)] = Self.plist,
            settings: [Swift.String: Swift.String]? = Self.settings,
            platform: Swift.String? = "27.0",
            workspace: Swift.String? = nil,
            claims: Swift.String? = nil
        ) -> Release.App.Check.Facts {
            .init(
                info: .init(plist: .dictionary(plist)),
                settings: settings,
                platform: platform,
                workspace: workspace,
                claims: claims
            )
        }

        static func failed(_ facts: Release.App.Check.Facts, _ app: Release.App = .example) -> [Release.App.Rule] {
            Release.App.Check.all(app, facts).filter { $0.failure != nil }.map(\.rule)
        }

        @Test
        func `a project meeting every rule passes every rule`() {
            let checks = Release.App.Check.all(.example, Self.facts())
            #expect(checks.map(\.rule) == Release.App.Rule.applying(to: Release.App.example.distribution))
            #expect(Self.failed(Self.facts()).isEmpty)
        }

        @Test(arguments: [
            ("SUFeedURL", Plist.string("http://example.com/example/appcast.xml"), Release.App.Rule.feed),
            ("SURequireSignedFeed", false, .signedFeed),
            ("SUVerifyUpdateBeforeExtraction", false, .verifyBeforeExtraction),
            ("SUPublicEDKey", .string("SPARKLE_PUBLIC_KEY_NOT_SET"), .publicKey),
        ])
        func `a wrong Info.plist key fails only its rule`(key: Swift.String, value: Plist, rule: Release.App.Rule) {
            let plist = Self.plist.map { $0.0 == key ? (key, value) : $0 }
            #expect(Self.failed(Self.facts(plist: plist)) == [rule])
        }

        @Test(arguments: [
            ("ENABLE_HARDENED_RUNTIME", "NO", Release.App.Rule.hardenedRuntime),
            ("ENABLE_APP_SANDBOX", "YES", .sandbox),
            ("DEVELOPMENT_TEAM", "AAAAAAAAAA", .team),
        ])
        func `a wrong build setting fails only its rule`(key: Swift.String, value: Swift.String, rule: Release.App.Rule) {
            var settings = Self.settings
            settings[key] = value
            #expect(Self.failed(Self.facts(settings: settings)) == [rule])
        }

        @Test
        func `a missing deployment target fails`() {
            var settings = Self.settings
            settings["MACOSX_DEPLOYMENT_TARGET"] = nil
            #expect(Self.failed(Self.facts(settings: settings)) == [.deploymentTarget])
        }

        @Test(arguments: [
            ("27.2", ".macOS(.v27)", false),
            ("27.1", ".macOS(.v27)", false),
            ("26.0", ".macOS(.v27)", false),
            ("27.0", ".macOS(.v27)", true),
            ("27", ".macOS(.v27)", true),
            ("27.2", ".macOS(.v27_2)", true),
            ("27.2", #".macOS("27.2")"#, true),
            ("27.2", #".iOS(.v27), .macOS("27.2.0")"#, true),
        ])
        func `the deployment target must be the package's macOS`(target: Swift.String, platforms: Swift.String, passes: Bool) {
            var settings = Self.settings
            settings["MACOSX_DEPLOYMENT_TARGET"] = target
            let platform = Release.App.Project.platform(manifest: "let package = Package(platforms: [\(platforms)])")
            #expect(Self.failed(Self.facts(settings: settings, platform: platform)) == (passes ? [] : [.deploymentTarget]))
        }

        @Test
        func `a package declaring no macOS fails the deployment target, and the failure names both versions`() {
            #expect(Self.failed(Self.facts(platform: nil)) == [.deploymentTarget])
            var settings = Self.settings
            settings["MACOSX_DEPLOYMENT_TARGET"] = "27.2"
            let failure = Release.App.Check.all(.example, Self.facts(settings: settings)).first { $0.rule == .deploymentTarget }?.failure
            #expect(failure?.contains("27.2") == true)
            #expect(failure?.contains("27.0") == true)
        }

        @Test
        func `a workspace that pins its own packages, or none, fails; unreadable claims fail theirs`() {
            #expect(Self.failed(Self.facts(workspace: "pins of its own")) == [.workspaceResolved])
            #expect(Self.failed(Self.facts(claims: "claims.toml states no claims")) == [.claims])
        }

        @Test
        func `an unreadable project fails every rule instead of passing`() {
            let facts = Release.App.Check.Facts(info: nil, settings: nil, platform: nil, workspace: "missing", claims: "missing")
            #expect(Self.failed(facts) == Release.App.Rule.applying(to: Release.App.example.distribution))
        }

        @Test
        func `only the rules that apply to the App Store are measured, and a Mac App Store build must be sandboxed`() {
            let rules = Release.App.Rule.applying(to: Release.App.listed().distribution)
            #expect(!rules.contains(.feed))
            #expect(!rules.contains(.claims))
            #expect(!rules.contains(.team))
            #expect(rules.contains(.bundle))
            var settings = Self.settings
            settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.example.listed"
            settings["MARKETING_VERSION"] = "1.0"
            settings["CURRENT_PROJECT_VERSION"] = "1"
            #expect(Self.failed(Self.facts(settings: settings), .listed()) == [.sandbox])
            #expect(Self.failed(Self.facts(settings: settings), .listed([.iOS])).isEmpty)
            settings["PRODUCT_BUNDLE_IDENTIFIER[config=Release]"] = "com.example.other"
            #expect(Self.failed(Self.facts(settings: settings), .listed([.iOS])) == [.bundle])
        }

        @Test
        func `an archive with the wrong numbers must not ship`() throws {
            let build = try #require(Release.App.Build.of(.listed(), "1.2", "2026-11-05"))
            let info = Release.App.Info(
                plist: .dictionary([
                    ("CFBundleIdentifier", .string("com.example.other")), ("CFBundleVersion", .string("1")), ("CFBundleShortVersionString", .string("1.1")),
                ])
            )
            #expect(build.refusals(store: info).count == 3)
            #expect(build.refusals(store: nil) == ["its Info.plist could not be read"])
        }

        static func failure(_ rule: Release.App.Rule, _ facts: Release.App.Check.Facts, _ app: Release.App = .example) -> Swift.String? {
            Release.App.Check.all(app, facts).first { $0.rule == rule }?.failure
        }

        @Test(arguments: [
            (Release.App.Rule.hardenedRuntime, "ENABLE_HARDENED_RUNTIME is not YES"),
            (.sandbox, "ENABLE_APP_SANDBOX is unset, its distribution says NO"),
            (.team, "DEVELOPMENT_TEAM is unset, not TEAM000000"),
            (.deploymentTarget, "MACOSX_DEPLOYMENT_TARGET is unset"),
        ])
        func `a project without a setting says that it is unset`(rule: Release.App.Rule, says: Swift.String) {
            #expect(Self.failure(rule, Self.facts(settings: [:])) == says)
            #expect(Self.failure(rule, Self.facts(settings: nil)) == "the project's build settings could not be read")
        }

        @Test
        func `a store app states its bundle identifier, its version and its build`() {
            let listed = Release.App.listed()
            #expect(Self.failure(.bundle, Self.facts(settings: [:]), listed) == "PRODUCT_BUNDLE_IDENTIFIER is unset, not com.example.listed")
            #expect(Self.failure(.version, Self.facts(settings: nil), listed) == "the project's build settings could not be read")
            #expect(Self.failure(.version, Self.facts(settings: [:]), listed) == "MARKETING_VERSION is unset")
            #expect(Self.failure(.version, Self.facts(settings: ["MARKETING_VERSION": "1.0"]), listed) == "CURRENT_PROJECT_VERSION is unset")
            #expect(Self.failure(.sandbox, Self.facts(settings: [:]), listed) == "ENABLE_APP_SANDBOX is unset, its distribution says YES")
        }

        @Test(arguments: [
            (Release.App.Rule.feed, "SUFeedURL is missing, not https://example.com/example/appcast.xml"),
            (.signedFeed, "SURequireSignedFeed is not true"),
            (.verifyBeforeExtraction, "SUVerifyUpdateBeforeExtraction is not true"),
            (.publicKey, "SUPublicEDKey is missing or not a base64 32-byte key"),
        ])
        func `an Info.plist without a key says what is missing`(rule: Release.App.Rule, says: Swift.String) {
            #expect(Self.failure(rule, Self.facts(plist: [])) == says)
        }

        @Test
        func `a feed that is declared without https is refused though the app states the same`() throws {
            let app = try Release.App.sold(at: "http://example.com/example", sandbox: .on)
            let plist = Self.plist.map { $0.0 == "SUFeedURL" ? ($0.0, Plist.string("http://example.com/example/appcast.xml")) : $0 }
            #expect(
                Self.failure(.feed, Self.facts(plist: plist), app)
                    == "SUFeedURL is http://example.com/example/appcast.xml, not http://example.com/example/appcast.xml"
            )
            #expect(Self.failure(.sandbox, Self.facts(), app) == "ENABLE_APP_SANDBOX is NO, its distribution says YES")
        }

        @Test
        func `a manifest without a macOS version states none`() {
            #expect(Release.App.Project.platform(manifest: "platforms: [.iOS(.v27)]") == nil)
            for (stated, version) in [(".v10_15", "10.15"), (".v27", "27.0"), (".v27_0", "27.0"), ("\"27.2.1\"", "27.2.1"), (" \"27\" ", "27.0")] {
                #expect(Release.App.Project.platform(manifest: "platforms: [.macOS(\(stated)), .iOS(.v26)]") == version)
            }
            #expect(Release.App.Project.version("27.2.0.0") == [27, 2])
            #expect(Release.App.Project.version("0") == [0, 0])
            #expect(Release.App.Project.version("") == [])
        }

        @Test
        func `the checks of an app are those of its project as it stands`() throws {
            let rehearsal = try Rehearsal()
            func failed() -> [Release.App.Rule] { rehearsal.app.checks(repository: rehearsal.world.repository, on: rehearsal.machine).filter { $0.failure != nil }.map(\.rule) }
            #expect(failed().isEmpty)
            rehearsal.write("Example.xcworkspace/xcshareddata/swiftpm/Package.resolved", "{}")
            #expect(failed() == [.workspaceResolved])
        }
    }
#endif
