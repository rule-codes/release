#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Host: Host.Interface, Sendable {
            public protocol Interface {
                func running() -> OCI.Distribution.Reference?

                func deploy(_ image: OCI.Distribution.Reference) throws(Release.Server.Cause) -> Release.Server.Handover

                func deployments() throws(Release.Server.Cause) -> [Release.Server.Deployment]

                func address(of addon: Release.Server.Database.Addon) throws(Release.Server.Cause) -> Release.Server.Database.Address

                func database(named addon: Release.Server.Database.Addon) throws(Release.Server.Cause) -> Release.Server.Database.Address
            }
        }
    }
#endif
