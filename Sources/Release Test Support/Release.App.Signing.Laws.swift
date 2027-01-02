#if App
    public import Release_App

    extension Release.App.Signing {
        public enum Laws {}
    }

    extension Release.App.Signing.Laws {
        public static func identities(_ signing: Release.App.Signing, team: Swift.String) -> Swift.Bool {
            let found = signing.identities(team: team)
            return !found.isEmpty && found.allSatisfy { $0.team == team }
        }

        public static func signature(
            _ signing: Release.App.Signing,
            _ path: Path::Path,
            as identity: Release.App.Signing.Identity
        ) throws(Release.App.Failure) -> Swift.Bool {
            try signing.sign(path, as: identity, keeping: .nothing)
            guard let signature = signing.read(path) else { return false }
            return signature.authority == identity.name && signature.team == identity.team && signature.runtime && signature.timestamped
        }

        public static func keeping(
            _ signing: Release.App.Signing,
            _ bundle: Path::Path,
            as identity: Release.App.Signing.Identity
        ) throws(Release.App.Failure) -> Swift.Bool {
            guard let before = signing.read(bundle)?.entitlements, !before.isEmpty else { return false }
            try signing.sign(bundle, as: identity, keeping: .bundle)
            return signing.read(bundle).map { Swift.Set($0.entitlements) } == Swift.Set(before)
        }
    }
#endif
