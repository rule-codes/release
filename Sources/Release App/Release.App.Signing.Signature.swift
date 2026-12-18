#if App
    extension Release.App.Signing {
        public struct Signature: Sendable, Equatable {
            public let authority: Swift.String?

            public let team: Swift.String?

            public let runtime: Swift.Bool

            public let timestamped: Swift.Bool

            public let entitlements: [Swift.String]

            public init(authority: Swift.String?, team: Swift.String?, runtime: Swift.Bool, timestamped: Swift.Bool, entitlements: [Swift.String]) {
                self.authority = authority
                self.team = team
                self.runtime = runtime
                self.timestamped = timestamped
                self.entitlements = entitlements
            }
        }
    }
#endif
