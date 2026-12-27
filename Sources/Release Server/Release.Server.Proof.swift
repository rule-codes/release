#if Server
    import Product_Macro
    public import Time

    extension Release.Server {
        @Memberwise
        public struct Proof: Sendable, Hashable {
            public let backup: Backup

            public let commit: Git.Object.ID

            public let made: Time.Instant

            public let migrations: [Migration]
        }
    }
#endif
