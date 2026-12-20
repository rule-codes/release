#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Registry: Registry.Interface, Sendable {
            public protocol Interface {
                func ready() throws(Release.Server.Cause)

                func kept(tree: Git.Object.ID) -> OCI.Distribution.Reference?

                func build(_ tag: OCI.Distribution.Reference, tree: Git.Object.ID) throws(Release.Server.Cause)

                func push(_ tag: OCI.Distribution.Reference) throws(Release.Server.Cause) -> OCI.Distribution.Reference

                func prune(keeping count: Cardinal)

                func settle(previous: OCI.Distribution.Reference?, healthy image: OCI.Distribution.Reference) throws(Release.Server.Cause)

                func retained() -> OCI.Distribution.Reference?
            }
        }
    }
#endif
