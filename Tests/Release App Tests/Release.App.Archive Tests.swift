#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Archive Tests` {
        final class Folders: Sendable {
            // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
            let paths = Mutex<Swift.Set<Path::Path>>([])

            var archive: Release.App.Archive {
                .init(
                    build: { input in _ = self.paths.withLock { $0.insert(input.request.archive) } },
                    export: { input throws(Release.App.Failure) in
                        guard self.paths.withLock({ $0.contains(input.archive) }) else { throw .init("no archive") }
                        _ = self.paths.withLock { $0.insert(input.folder) }
                    }
                )
            }

            func exists(_ path: Path::Path) -> Swift.Bool { paths.withLock { $0.contains(path) } }
        }

        @Test
        func `an archive and its export stand where they were asked for`() throws {
            let request = Release.App.Archive.Request(workspace: "/app/Example.xcworkspace", scheme: "Example", archive: "/out/Example.xcarchive")
            func holds(_ archive: Release.App.Archive, _ folders: Folders) throws -> Swift.Bool {
                try Release.App.Archive.Laws.place(archive, request, as: .developerID, to: "/out/export", exists: folders.exists)
            }
            let folders = Folders()
            #expect(try holds(folders.archive, folders))
            let (unbuilt, unexported) = (Folders(), Folders())
            #expect(try !holds(.init(answering: Interface.Replaced(unbuilt.archive, Release.App.Archive.Build.self) { _ throws(Release.App.Failure) in }), unbuilt))
            #expect(try !holds(.init(answering: Interface.Replaced(unexported.archive, Release.App.Archive.Export.self) { _ throws(Release.App.Failure) in }), unexported))
        }
    }
#endif
