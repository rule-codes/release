#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Source: Source.Interface, Sendable {
            public protocol Interface {
                func prepare() throws(Release.Server.Cause) -> Release.Server.Checkout

                func commit(_ message: Swift.String) throws(Release.Server.Cause) -> Release.Server.Commit

                func newest() throws(Release.Server.Cause) -> Git.Object.ID

                func head(of repository: IETF.RFC.`3986`.URI) throws(Release.Server.Cause) -> Git.Object.ID

                func follows(_ later: Git.Object.ID, _ earlier: Git.Object.ID) -> Swift.Bool

                func resolved(at commit: Git.Object.ID) -> Swift.String?

                func record(_ commit: Git.Object.ID, over expected: Git.Object.ID) -> Release.Server.Record
            }
        }
    }

    extension Release.Server {
        public struct Checkout: Sendable, Equatable {
            public let head: Git.Object.ID

            public let discarded: [Path::Path]

            public init(head: Git.Object.ID, discarded: [Path::Path] = []) {
                self.head = head
                self.discarded = discarded
            }
        }
    }
#endif
