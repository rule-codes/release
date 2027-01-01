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

        final class Said: Sendable {
            // SAFETY: a Mutex, not an actor: it guards only one append and the read after it, none across an await.
            let lines = Mutex<[Swift.String]>([])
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

        @Test
        func `every step but the build is the registry's own`() throws {
            let commit = try Git.Object.ID(Swift.String(repeating: "c1", count: 20))
            let tag = try OCI.Distribution.Reference("ghcr.io/owner/product:tag")
            let previous = try OCI.Distribution.Reference("ghcr.io/owner/product:previous")
            let said = Said()
            let registry = Release.Server.Registry(
                kept: { input in
                    said.lines.withLock { $0.append("kept \(input.commit)") }
                    return previous
                },
                build: { _ throws(Release.Server.Cause) in },
                push: { input throws(Release.Server.Cause) in
                    said.lines.withLock { $0.append("push \(input.tag)") }
                    return input.tag
                },
                prune: { input in said.lines.withLock { $0.append("prune \(input.count)") } },
                settle: { input throws(Release.Server.Cause) in
                    said.lines.withLock { $0.append("settle \(input.previous == previous) \(input.image)") }
                },
                healthy: { _ in [previous] }
            ).stating(commitIn: "/unused")
            #expect(registry.kept(commit: commit) == previous)
            #expect(try registry.push(tag) == tag)
            registry.prune(keeping: 3)
            try registry.settle(previous: previous, healthy: tag)
            #expect(registry.healthy() == [previous])
            #expect(
                said.lines.withLock { $0 } == ["kept \(commit)", "push \(tag)", "prune \(Cardinal(3))", "settle true \(tag)"]
            )
        }
    }
#endif
