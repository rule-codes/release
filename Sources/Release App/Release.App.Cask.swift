#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Cask: Cask.Interface, Sendable {
            public protocol Interface {
                func ready() -> Swift.String?

                func render(_ entry: Release.App.Cask.Entry) -> Swift.String?

                func publish(_ cask: Swift.String, as identifier: Swift.String) throws(Release.App.Failure)
            }
        }
    }
#endif
