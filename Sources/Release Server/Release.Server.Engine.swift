#if Server
    public import IETF_RFC_3986
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Engine: Engine.Interface, Sendable {
            public protocol Interface {
                func network(_ name: Swift.String) throws(Release.Server.Cause)

                func start(_ container: Release.Server.Container) throws(Release.Server.Cause)

                func execute(_ arguments: [Swift.String], in container: Swift.String) throws(Release.Server.Cause)

                func address(of container: Swift.String, port: IETF.RFC.`3986`.URI.Port) -> Swift.String?

                func running(_ container: Swift.String) -> Swift.Bool

                func log(of container: Swift.String, lines: Int) -> Swift.String

                func remove(_ containers: [Swift.String], network: Swift.String)
            }
        }
    }

    extension Release.Server {
        public struct Container: Sendable, Equatable {
            public let name: Swift.String
            public let image: Swift.String
            public let network: Swift.String
            public let platform: Swift.String?
            public let environment: [Swift.String: Swift.String]

            public let port: IETF.RFC.`3986`.URI.Port?

            public init(
                name: Swift.String,
                image: Swift.String,
                network: Swift.String,
                platform: Swift.String? = nil,
                environment: [Swift.String: Swift.String] = [:],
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
