#if App
    import Release_App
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
            let bytes = Array("a /Users/me path and nothing secret".utf8).map(Byte.init(bitPattern:))
            #expect(publisher.forbidden(in: bytes) == ["/Users/"])
            #expect(publisher.forbidden(in: []).isEmpty)
        }

        @Test(arguments: [
            ("ab", "ab", true), ("xab", "ab", true), ("abx", "ab", true), ("aab", "ab", true), ("ababc", "abc", true), ("a", "a", true),
            ("a", "ab", false), ("ba", "ab", false), ("axb", "ab", false), ("abc", "", false),
        ])
        func `a forbidden string is found wherever it stands, and an empty one nowhere`(file: Swift.String, forbidden: Swift.String, found: Bool) {
            let publisher = Release.App.Publisher(site: "/site", forbidden: [forbidden], build: [], deploy: [], acknowledge: "", product: { page, _ in page })
            #expect(publisher.forbidden(in: file.utf8.map(Byte.init(bitPattern:))) == (found ? [forbidden] : []))
        }
    }
#endif
