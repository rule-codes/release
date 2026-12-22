#if App
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Store.Platform Tests` {
        @Test
        func `an archive is built for any device of its platform`() {
            #expect(Release.App.Store.Platform.allCases.map(\.destination) == ["generic/platform=macOS", "generic/platform=iOS"])
        }
    }
#endif
