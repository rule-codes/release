#if Server
    import Product_Macro
    extension Release.Server.Contents {
        @Memberwise
        public struct Entry: Sendable, Hashable {
            public let kind: Kind

            public let name: Swift.String

            public let value: Swift.String
        }
    }
#endif
