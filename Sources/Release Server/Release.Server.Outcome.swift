#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Outcome: Sendable, Hashable {
            public let commit: Git.Object.ID

            public let image: OCI.Distribution.Reference

            public let previous: OCI.Distribution.Reference?

            public let pins: Pins

            @Default([]) public let held: [Package.Resolution.Reference.Identity]
        }
    }
#endif
