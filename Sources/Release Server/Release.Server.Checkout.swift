#if Server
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
