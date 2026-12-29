#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Page: Sendable, Hashable {
            public let folder: Path::Path

            public let product: Package.Product.Name
        }
    }

    extension Release.Server.Page {
        public static func sdk(_ toolchain: Release.Server.Toolchain) -> Swift.String { "swift-\(toolchain.version)-RELEASE_wasm" }

        public static let features = ["bulk-memory", "multivalue", "mutable-globals", "nontrapping-float-to-int", "reference-types", "sign-ext"]
    }
#endif
