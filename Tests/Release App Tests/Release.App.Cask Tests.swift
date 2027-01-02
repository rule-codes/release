#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Testing

    @Suite
    struct `Release.App.Cask Tests` {
        @Test
        func `a cask states the version and the digest of the archive it installs`() throws {
            let build = try #require(Release.App.Build.of())
            let entry = Release.App.Cask.Entry(
                build: build,
                direct: .example,
                sha256: NIST.FIPS.`180`.SHA256.digest([]),
                requirements: .init(minimum: "15.0", architectures: ["arm64"])
            )
            func cask(_ render: @escaping @Sendable (Release.App.Cask.Entry) -> Swift.String?) -> Release.App.Cask {
                .init(ready: { _ in nil }, render: { input in render(input.entry) }, publish: { _ in })
            }
            #expect(Release.App.Cask.Laws.contents(cask { "version \"\($0.build.version)\"\nsha256 \"\($0.sha256.hex)\"" }, entry))
            #expect(!Release.App.Cask.Laws.contents(cask { "version \"\($0.build.version)\"\nsha256 :no_check" }, entry))
            #expect(!Release.App.Cask.Laws.contents(cask { "version :latest\nsha256 \"\($0.sha256.hex)\"" }, entry))
        }
    }
#endif
