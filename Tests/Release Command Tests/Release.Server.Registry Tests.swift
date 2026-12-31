#if Command
    import File_System
    import File_System_Interface
    import Git
    import Path
    import Synchronization
    import Testing
    import Release_Command
    import Release_Server

    @Suite
    struct `Release.Server.Registry Tests` {
        final class Built: Sendable {
            // SAFETY: a Mutex, not an actor: it guards only one append and the read after it, none across an await.
            let heads = Mutex<[Swift.String]>([])
        }

        @Test
        func `the image is built with its commit already in the build context`() throws {
            let folder = try #require(Path::Path(checking: "/tmp/release-stating-\(Swift.UInt64.random(in: .min ... .max))"))
            defer { _ = try? File.System.Writing.system.delete(at: folder, contents: .deleted) }
            let built = Built()
            let commit = try Git.Object.ID(Swift.String(repeating: "c1", count: 20))
            let registry = Release.Server.Registry(
                kept: { _ in nil },
                build: { _ throws(Release.Server.Cause) in
                    do {
                        let bytes = try File.System.Reading.system.bytes(at: folder / (".build/image/HEAD" as Path::Path))
                        built.heads.withLock { $0.append(Swift.String(decoding: bytes.map(\.bitPattern), as: Swift.UTF8.self)) }
                    } catch {
                        throw Release.Server.Cause("\(error)")
                    }
                },
                push: { input throws(Release.Server.Cause) in input.tag },
                prune: { _ in },
                settle: { _ throws(Release.Server.Cause) in },
                healthy: { _ in [] }
            )
            try registry.stating(commitIn: folder).build(.init("ghcr.io/owner/product:tag"), commit: commit)
            #expect(built.heads.withLock { $0 } == ["\(commit)\n"])
        }
    }
#endif
