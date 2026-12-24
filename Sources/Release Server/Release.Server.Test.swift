#if Server
    extension Release.Server {
        public struct Test: Sendable, Hashable {
            public let filter: Swift.String

            public init(_ filter: Swift.String) {
                self.filter = filter
            }
        }
    }
#endif
