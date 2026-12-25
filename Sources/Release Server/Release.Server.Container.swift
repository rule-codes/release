#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Container: Sendable, Hashable {
            public let name: Engine.Name
            public let image: OCI.Distribution.Reference
            public let network: Engine.Name
            @Default(nil) public let platform: OCI.Image.Platform?
            @Default([:]) public let environment: [Environment.Name: Swift.String]

            @Default(nil) public let port: IETF.RFC.`3986`.URI.Port?
        }
    }
#endif
