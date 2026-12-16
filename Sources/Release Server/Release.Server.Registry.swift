#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Registry: Registry.Interface, Sendable {
            public protocol Interface {
                func kept(tree: Swift.String) -> Swift.String?

                func build(_ tag: Swift.String, tree: Swift.String) throws(Release.Server.Cause)

                func push(_ tag: Swift.String) throws(Release.Server.Cause) -> Swift.String

                func prune(keeping count: Int)
            }
        }
    }
#endif
