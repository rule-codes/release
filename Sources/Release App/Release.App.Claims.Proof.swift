#if App
    public import Cardinal

    extension Release.App.Claims {
        public struct Proof: Sendable, Equatable {
            public let succeeded: Swift.Bool

            public let said: Swift.String

            public let proven: Cardinal

            public let failures: [Swift.String]

            public let limits: [Swift.String]

            public init(succeeded: Swift.Bool, said: Swift.String, proven: Cardinal, failures: [Swift.String], limits: [Swift.String]) {
                self.succeeded = succeeded
                self.said = said
                self.proven = proven
                self.failures = failures
                self.limits = limits
            }
        }
    }

    extension Release.App.Claims.Proof {
        public static let reach = "A pass means the named tests ran and passed, not that they prove the wording: that is read from their assertions."
    }
#endif
