#if App
    import Product_Macro
    extension Release.App.Signing {
        @Memberwise
        public struct Signature: Sendable, Hashable {
            public let authority: Swift.String?

            public let team: Swift.String?

            public let runtime: Swift.Bool

            public let timestamped: Swift.Bool

            public let entitlements: [Swift.String]
        }
    }
#endif
