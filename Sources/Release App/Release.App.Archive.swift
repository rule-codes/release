#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Archive: Archive.Interface, Sendable {
            public protocol Interface {
                func build(_ request: Release.App.Archive.Request) throws(Release.App.Failure)

                func export(_ archive: Path::Path, as method: Release.App.Archive.Method, to folder: Path::Path) throws(Release.App.Failure)
            }
        }
    }
#endif
