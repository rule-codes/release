#if App
    import Product_Macro
    extension Release.App.Feed {
        @Memberwise
        public struct Item: Sendable, Hashable {
            public let name: Swift.String

            public let version: Version.Tools

            public let build: Swift.String

            public let date: Time.Instant

            public let minimum: Swift.String

            public let notes: Swift.String?

            public let url: IETF.RFC.`3986`.URI

            public let signature: Swift.String
        }
    }
#endif
