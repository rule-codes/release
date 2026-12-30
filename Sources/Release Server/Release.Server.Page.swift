#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Page: Sendable, Hashable {
            public let folder: Path::Path

            public let product: Package.Product.Name

            @Default(Kit.full) public let kit: Kit
        }
    }

    extension Release.Server.Page {
        public static let features = ["bulk-memory", "multivalue", "mutable-globals", "nontrapping-float-to-int", "reference-types", "sign-ext"]

        public static let autolinking = ".swift1_autolink_entries"
    }
#endif
