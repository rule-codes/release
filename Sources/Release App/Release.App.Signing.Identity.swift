#if App
    extension Release.App.Signing {
        public struct Identity: Sendable, Equatable {
            public let name: Swift.String

            public let team: Swift.String

            public let expiry: Time.Instant?

            public init(name: Swift.String, team: Swift.String, expiry: Time.Instant?) {
                self.name = name
                self.team = team
                self.expiry = expiry
            }
        }
    }
#endif
