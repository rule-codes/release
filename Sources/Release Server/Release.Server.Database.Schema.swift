#if Server
    import Product_Macro
    extension Release.Server.Database {
        @Memberwise
        public struct Schema: Sendable, Hashable {
            public let addon: Addon

            public let name: ISO.`9075`.`2`.Identifier
        }
    }

    extension Release.Server.Database.Schema {
        var absent: Release.Server.Cause { .init("there is no schema \(name.delimited) of \(addon.underlying)") }
    }

    extension Release.Server.Database.Schema: CustomStringConvertible {
        public var description: Swift.String { "the schema \(name.delimited) of \(addon.underlying)" }
    }
#endif
