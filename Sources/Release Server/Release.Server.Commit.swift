#if Server
    extension Release.Server {
        public struct Commit: Sendable, Equatable {
            public let id: Git.Object.ID
            public let tree: Git.Object.ID

            public init(id: Git.Object.ID, tree: Git.Object.ID) {
                self.id = id
                self.tree = tree
            }
        }
    }

    extension Release.Server.Commit {
        public var short: Swift.String { Release.Server.abbreviated(id) }
    }

    extension Release.Server {
        package static func abbreviated(_ object: Git.Object.ID) -> Swift.String {
            Swift.String("\(object)".prefix(7))
        }
    }
#endif
