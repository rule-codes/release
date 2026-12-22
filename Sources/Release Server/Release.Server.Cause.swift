#if Server
    extension Release.Server {
        public struct Cause: Swift.Error, Sendable, Hashable {
            public let text: Swift.String

            public init(_ text: Swift.String) {
                self.text = text
            }
        }
    }
#endif
