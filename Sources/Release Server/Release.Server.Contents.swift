#if Server
    extension Release.Server {
        public struct Contents: Sendable, Hashable {
            public let entries: [Entry]

            public init(_ entries: [Entry]) {
                self.entries = entries
            }
        }
    }
#endif
