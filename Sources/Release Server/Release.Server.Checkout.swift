#if Server
    extension Release.Server {
        public struct Checkout: Sendable, Equatable {
            public let head: Git.Object.ID

            public let discarded: [Path::Path]

            public let replaced: Swift.String?

            public init(head: Git.Object.ID, discarded: [Path::Path] = [], replaced: Swift.String? = nil) {
                self.head = head
                self.discarded = discarded
                self.replaced = replaced
            }
        }
    }

    extension Release.Server.Checkout {
        var lines: [Swift.String] {
            (replaced.map { ["the clone was of \($0), not of this server's repository, so a fresh clone took its place"] } ?? [])
                + discarded.map { "discarded a local change in the clone: \($0)" }
        }
    }
#endif
