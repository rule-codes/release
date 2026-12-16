#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Source: Source.Interface, Sendable {
            public protocol Interface {
                func prepare() throws(Release.Server.Cause) -> Release.Server.Checkout

                func commit(_ message: Swift.String) throws(Release.Server.Cause) -> Release.Server.Commit

                func newest() throws(Release.Server.Cause) -> Swift.String

                func follows(_ later: Swift.String, _ earlier: Swift.String) -> Swift.Bool

                func resolved(at commit: Swift.String) -> Swift.String?

                func record(_ commit: Swift.String, over expected: Swift.String) -> Release.Server.Record
            }
        }
    }

    extension Release.Server {
        public struct Checkout: Sendable, Equatable {
            public let head: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: paths inside the repository as git names them, shown in the log as written.
            public let discarded: [Swift.String]

            public init(
                head: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: paths inside the repository as git names them, shown in the log as written.
                discarded: [Swift.String] = []
            ) {
                self.head = head
                self.discarded = discarded
            }
        }

        public struct Commit: Sendable, Equatable {
            public let id: Swift.String
            public let short: Swift.String
            public let tree: Swift.String

            public init(id: Swift.String, short: Swift.String, tree: Swift.String) {
                self.id = id
                self.short = short
                self.tree = tree
            }
        }

        public enum Record: Sendable, Equatable {
            case recorded

            case moved(Swift.String)

            case refused(Release.Server.Cause)
        }
    }
#endif
