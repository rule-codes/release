#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Signing: Signing.Interface, Sendable {
            public protocol Interface {
                func identities(team: Swift.String) -> [Release.App.Signing.Identity]

                func sign(_ path: Path::Path, as identity: Release.App.Signing.Identity, keeping: Release.App.Signing.Keeping) throws(Release.App.Failure)

                func inspect(_ path: Path::Path) -> Release.App.Signing.Signature?

                func assess(_ app: Path::Path) throws(Release.App.Failure)
            }
        }
    }
#endif
