#if App
    import Release_App
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Project Tests` {
        @Test
        func `an xcconfig is read, leaving out comments and conditions`() {
            let settings = Release.App.Project.configuration(
                """
                // A comment = not a setting
                MARKETING_VERSION = 1.1
                CURRENT_PROJECT_VERSION=20261105
                PRODUCT_BUNDLE_IDENTIFIER[sdk=iphoneos*] = com.example.other
                """
            )
            #expect(settings == ["MARKETING_VERSION": "1.1", "CURRENT_PROJECT_VERSION": "20261105"])
        }

        @Test
        func `a leaf holds the host, workspace, project and acknowledgements, and none without a leaf`() throws {
            let plain = try Release.App(identifier: "x", name: "Example", team: "T", distribution: .direct(.example), bundle: "b", summary: "s")
            #expect(plain.leaf == nil)
            #expect(plain.host.string == "Hosts/Example")
            #expect(plain.workspace.string == "Example.xcworkspace")
            #expect(plain.settings.string == "Hosts/Example/Example.xcodeproj/project.xcproj")
            let leafed = try Release.App(identifier: "x", name: "Example", team: "T", distribution: .direct(.example), bundle: "b", summary: "s", leaf: "example-app")
            #expect(leafed.leaf?.string == "example-app")
            #expect(leafed.host.string == "example-app/Hosts/Example")
            #expect(leafed.workspace.string == "example-app/Example.xcworkspace")
            #expect(leafed.settings.string == "example-app/Hosts/Example/Example.xcodeproj/project.xcproj")
            #expect(leafed.claims.string == "claims.toml")
            let direct = try Release.App.Direct(identifier: "x", name: "Example", sandbox: .off, keychain: "k", zap: [], site: Release.App.Direct.example.site, leaf: "example-app")
            #expect(direct.acknowledgements.string == "example-app/Hosts/Example/Example/Acknowledgements.txt")
            #expect(Release.App.Direct.example.acknowledgements.string == "Hosts/Example/Example/Acknowledgements.txt")
        }

        @Test
        func `only the publisher's forbidden strings are found in a shipped file`() {
            let publisher = Release.App.Publisher(site: "/site", forbidden: ["SECRET", "/Users/"], build: [], deploy: [], acknowledge: "", product: { page, _ in page })
            let bytes = [Byte](utf8: "a /Users/me path and nothing secret")
            #expect(publisher.forbidden(in: bytes) == ["/Users/"])
            #expect(publisher.forbidden(in: []).isEmpty)
        }

        @Test(arguments: [
            ("ab", "ab", true), ("xab", "ab", true), ("abx", "ab", true), ("aab", "ab", true), ("ababc", "abc", true), ("a", "a", true),
            ("a", "ab", false), ("ba", "ab", false), ("axb", "ab", false), ("abc", "", false),
        ])
        func `a forbidden string is found wherever it stands, and an empty one nowhere`(file: Swift.String, forbidden: Swift.String, found: Bool) {
            let publisher = Release.App.Publisher(site: "/site", forbidden: [forbidden], build: [], deploy: [], acknowledge: "", product: { page, _ in page })
            #expect(publisher.forbidden(in: [Byte](utf8: file)) == (found ? [forbidden] : []))
        }

        final class Settings: Sendable {
            // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
            let text = Mutex("")

            func write(_ text: Swift.String) { self.text.withLock { $0 = text } }

            var project: Release.App.Project {
                .init(
                    settings: { input in input.target == "Example" ? Release.App.Project.configuration(self.text.withLock { $0 }) : nil },
                    products: { input in input.target == "Example" ? ["Example Core"] : nil }
                )
            }
        }

        @Test
        func `a target the project lacks has no products`() {
            let project = Settings().project
            #expect(Release.App.Project.Laws.targets(project, "Example", without: "Other", in: "/app/project.xcproj"))
            let empty = Release.App.Project(answering: Interface.Replaced(project, Release.App.Project.Products.self) { _ in [] })
            #expect(!Release.App.Project.Laws.targets(empty, "Example", without: "Other", in: "/app/project.xcproj"))
        }

        @Test
        func `the settings are those the project states now`() throws {
            let build = try #require(Release.App.Build.of())
            let text = "MARKETING_VERSION = 0.9\nCURRENT_PROJECT_VERSION = 20261001\n"
            let settings = Settings()
            #expect(try Release.App.Project.Laws.versions(settings.project, build, in: "/app/project.xcproj", text, write: settings.write))
            let stale = Release.App.Project(
                answering: Interface.Replaced(settings.project, Release.App.Project.Settings.self) { _ in Release.App.Project.configuration(text) }
            )
            #expect(try !Release.App.Project.Laws.versions(stale, build, in: "/app/project.xcproj", text, write: settings.write))
        }
    }
#endif
