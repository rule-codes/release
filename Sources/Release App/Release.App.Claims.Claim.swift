#if App
    extension Release.App.Claims {
        public struct Claim: Sendable, Equatable {
            public let id: Swift.String

            public let says: Swift.String

            public let tests: [Swift.String]

            public let limit: Swift.String?

            public init(id: Swift.String, says: Swift.String, tests: [Swift.String], limit: Swift.String? = nil) {
                self.id = id
                self.says = says
                self.tests = tests
                self.limit = limit
            }
        }
    }
#endif
