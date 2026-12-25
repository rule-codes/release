#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Registry: Registry.Interface, Sendable {
            public protocol Interface {
                func kept(commit: Git.Object.ID) -> OCI.Distribution.Reference?

                func build(_ tag: OCI.Distribution.Reference, commit: Git.Object.ID) throws(Release.Server.Cause)

                func push(_ tag: OCI.Distribution.Reference) throws(Release.Server.Cause) -> OCI.Distribution.Reference

                func prune(keeping count: Cardinal)

                func settle(previous: OCI.Distribution.Reference?, healthy image: OCI.Distribution.Reference) throws(Release.Server.Cause)

                func healthy() -> [OCI.Distribution.Reference]
            }
        }
    }
#endif
