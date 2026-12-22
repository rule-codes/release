#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Publisher: Publisher.Interface, Sendable {
            public protocol Interface {
                func publish(_ texts: [Git.Path: Swift.String], subject: Swift.String, to publication: Release.Server.Publication) throws(Release.Server.Cause) -> Release.Server.Published
            }
        }
    }
#endif
