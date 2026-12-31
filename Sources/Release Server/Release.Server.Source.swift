#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Source: Source.Interface, Sendable {
            public protocol Interface {
                func prepare() throws(Release.Server.Cause) -> Release.Server.Checkout

                func commit(_ message: Swift.String) throws(Release.Server.Cause) -> Release.Server.Commit

                func join(_ commit: Git.Object.ID, to head: Git.Object.ID) throws(Release.Server.Cause)

                func contains(_ commit: Git.Object.ID, in descendant: Git.Object.ID) -> Swift.Bool

                func checkout(_ commit: Git.Object.ID) throws(Release.Server.Cause)

                func place(_ commit: Git.Object.ID) throws(Release.Server.Cause)

                func head(of repository: IETF.RFC.`3986`.URI) throws(Release.Server.Cause) -> Git.Object.ID

                func resolved(at commit: Git.Object.ID) -> Swift.String?

                func manifest(at commit: Git.Object.ID) -> Swift.String?

                func migrating(at commit: Git.Object.ID) throws(Release.Server.Cause) -> Release.Server.Migration.File?

                func record(_ commit: Git.Object.ID, over expected: Git.Object.ID) -> Release.Server.Record
            }
        }
    }
#endif
