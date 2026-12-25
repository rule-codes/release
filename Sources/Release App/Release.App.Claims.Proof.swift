#if App
    public import Cardinal
    import Product_Macro

    extension Release.App.Claims {
        @Memberwise
        public struct Proof: Sendable, Hashable {
            public let succeeded: Swift.Bool

            public let said: Swift.String

            public let proven: Cardinal

            public let failures: [Swift.String]

            public let limits: [Swift.String]
        }
    }

    extension Release.App.Claims.Proof {
        public static let reach = "A pass means the named tests ran and passed, not that they prove the wording: that is read from their assertions."
    }
#endif
