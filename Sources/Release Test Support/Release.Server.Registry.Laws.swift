#if Server
    public import Release_Server

    extension Release.Server.Registry {
        public enum Laws {}
    }

    extension Release.Server.Registry.Laws {
        public static func keeping(
            _ registry: Release.Server.Registry,
            _ tag: OCI.Distribution.Reference,
            commit: Git.Object.ID,
            without absent: Git.Object.ID
        ) throws(Release.Server.Cause) -> Swift.Bool {
            guard registry.kept(commit: commit) == nil else { return false }
            try registry.build(tag, commit: commit)
            return registry.kept(commit: commit) == tag && registry.kept(commit: absent) == nil
        }

        public static func settling(
            _ registry: Release.Server.Registry,
            _ first: OCI.Distribution.Reference,
            then second: OCI.Distribution.Reference
        ) throws(Release.Server.Cause) -> Swift.Bool {
            try registry.settle(previous: nil, healthy: first)
            guard registry.healthy().first == first else { return false }
            try registry.settle(previous: first, healthy: second)
            guard registry.healthy().first == second, registry.healthy().first(where: { $0 != second }) == first else { return false }
            try registry.settle(previous: nil, healthy: first)
            return registry.healthy().first == first
        }
    }
#endif
