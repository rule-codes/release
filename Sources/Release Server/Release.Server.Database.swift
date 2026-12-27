#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Database: Sendable, Hashable {
            public let addon: Addon

            public let schemas: [ISO.`9075`.`2`.Identifier]

            public let backup: Path::Path

            public let variable: Environment.Name

            @Default(["--migrate"]) public let migrating: [Swift.String]
        }
    }

    extension Release.Server.Database {
        public typealias Addon = Tagged<Release.Server.Database, Swift.String>
    }
#endif
