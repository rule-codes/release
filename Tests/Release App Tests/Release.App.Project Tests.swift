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
        func `only the publisher's forbidden strings are found in a shipped file`() {
            let publisher = Release.App.Publisher(site: "/site", forbidden: ["SECRET", "/Users/"], build: [], deploy: [], acknowledge: "", product: { page, _ in page })
            let bytes = Array("a /Users/me path and nothing secret".utf8).map(Byte.init(bitPattern:))
            #expect(publisher.forbidden(in: bytes) == ["/Users/"])
            #expect(publisher.forbidden(in: []).isEmpty)
        }
    }
#endif
