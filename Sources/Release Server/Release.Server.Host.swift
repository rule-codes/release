#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Host: Host.Interface, Sendable {
            public protocol Interface {
                func ready() throws(Release.Server.Cause)

                func running() -> OCI.Distribution.Reference?

                func deploy(_ image: OCI.Distribution.Reference) throws(Release.Server.Cause) -> Release.Server.Handover

                func deployments() throws(Release.Server.Cause) -> [Release.Server.Deployment]
            }
        }
    }

    extension Release.Server {
        public struct Handover: Sendable, Equatable {
            public let commit: Git.Object.ID
            public let said: Swift.String

            public init(commit: Git.Object.ID, said: Swift.String) {
                self.commit = commit
                self.said = said
            }
        }
    }
#endif
