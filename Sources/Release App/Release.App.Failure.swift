#if App
    extension Release.App {
        public struct Failure: Swift.Error, Hashable, CustomStringConvertible {
            public let description: Swift.String

            public init(_ description: Swift.String) {
                self.description = description
            }
        }
    }
#endif
