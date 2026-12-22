#if App
    extension Release.App.Claims {
        public struct Unreadable: Swift.Error, Sendable, Hashable, CustomStringConvertible {
            public let description: Swift.String

            public init(_ description: Swift.String) {
                self.description = description
            }
        }
    }
#endif
