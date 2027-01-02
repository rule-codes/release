#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Testing

    @Suite
    struct `Release.App.Upload Tests` {
        @Test
        func `an archive that is not there is not sent`() async throws {
            let upload = Release.App.Upload(
                ready: { _ in nil },
                send: { input throws(Release.App.Failure) in
                    guard input.archive == "/out/Listed.xcarchive" else { throw .init("no archive") }
                }
            )
            let (archive, absent): (Path::Path, Path::Path) = ("/out/Listed.xcarchive", "/out/None.xcarchive")
            #expect(try await Release.App.Upload.Laws.absence(upload, archive, without: absent, for: .macOS))
            let silent = Release.App.Upload(answering: Interface.Replaced(upload, Release.App.Upload.Send.self) { _ throws(Release.App.Failure) in })
            #expect(try await !Release.App.Upload.Laws.absence(silent, archive, without: absent, for: .macOS))
        }
    }
#endif
