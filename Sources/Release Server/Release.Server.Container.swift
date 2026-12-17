#if Server
    extension Release.Server {
        public struct Container: Sendable, Equatable {
            public let name: Engine.Name
            public let image: OCI.Distribution.Reference
            public let network: Engine.Name
            public let platform: OCI.Image.Platform?
            public let environment: [Environment.Name: Swift.String]

            public let port: IETF.RFC.`3986`.URI.Port?

            public init(
                name: Engine.Name,
                image: OCI.Distribution.Reference,
                network: Engine.Name,
                platform: OCI.Image.Platform? = nil,
                environment: [Environment.Name: Swift.String] = [:],
                port: IETF.RFC.`3986`.URI.Port? = nil
            ) {
                self.name = name
                self.image = image
                self.network = network
                self.platform = platform
                self.environment = environment
                self.port = port
            }
        }
    }
#endif
