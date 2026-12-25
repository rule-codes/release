#if App
    import Product_Macro
    extension Release.App.Archive {
        @Memberwise
        public struct Request: Sendable, Hashable {
            public let workspace: Path::Path

            public let scheme: Swift.String

            @Default(nil) public let platform: Release.App.Store.Platform?

            @Default(nil) public let team: Swift.String?

            public let archive: Path::Path

            @Default(nil) public let derived: Path::Path?
        }
    }
#endif
