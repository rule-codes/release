#if App
    import IETF_RFC_4648
    import Product_Macro

    extension Release.App.Check {
        @Memberwise
        public struct Facts: Sendable, Hashable {
            public let info: Release.App.Info?

            public let settings: [Swift.String: Swift.String]?

            public let platform: Swift.String?

            public let resolved: Swift.Bool

            public let workspace: Swift.String?

            public let claims: Swift.String?
        }
    }
#endif
