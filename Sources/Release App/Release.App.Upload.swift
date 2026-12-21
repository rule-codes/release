#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Upload: Upload.Interface, Sendable {
            public protocol Interface {
                func ready() -> Swift.String?

                func send(_ archive: Path::Path, for platform: Release.App.Store.Platform) async throws(Release.App.Failure)
            }
        }
    }
#endif
