#if Command
    import Byte
    import File_System
    import File_System_Interface
    import Git
    public import Path
    public import Release_Server

    extension Release.Server.Registry {
        public func stating(commitIn package: Path::Path) -> Self {
            let registry = self
            return Self(
                kept: { input in registry.kept(commit: input.commit) },
                build: { input throws(Release.Server.Cause) in
                    let head = package / (".build/image/HEAD" as Path::Path)
                    do {
                        try File.System.Writing.system.write([Byte](utf8: "\(input.commit)\n"), to: head, intermediates: .created, options: .init())
                    } catch {
                        throw Release.Server.Cause("the commit of the image was not written to \(head): \(error)")
                    }
                    try registry.build(input.tag, commit: input.commit)
                },
                push: { input throws(Release.Server.Cause) in try registry.push(input.tag) },
                prune: { input in registry.prune(keeping: input.count) },
                settle: { input throws(Release.Server.Cause) in try registry.settle(previous: input.previous, healthy: input.image) },
                healthy: { _ in registry.healthy() }
            )
        }
    }
#endif
