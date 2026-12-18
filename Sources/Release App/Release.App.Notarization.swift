#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Notarization: Notarization.Interface, Sendable {
            public protocol Interface {
                func ready() -> Swift.String?

                func notarize(_ archive: Path::Path) throws(Release.App.Failure)

                func staple(_ app: Path::Path) throws(Release.App.Failure)
            }
        }
    }
#endif
