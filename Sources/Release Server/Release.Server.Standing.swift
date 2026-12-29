#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Standing: Sendable, Hashable {
            public let tables: Cardinal

            public let frozen: Cardinal

            public let marked: Swift.Bool
        }
    }

    extension Release.Server.Standing {
        public var refusing: Swift.Bool { marked && frozen == tables }

        public var writable: Swift.Bool { !marked && frozen == .zero }
    }
#endif
