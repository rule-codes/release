#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Engine: Engine.Interface, Sendable {
            public protocol Interface {
                func network(_ name: Release.Server.Engine.Name) throws(Release.Server.Cause)

                func start(_ container: Release.Server.Container) throws(Release.Server.Cause)

                func execute(_ arguments: [Swift.String], in container: Release.Server.Engine.Name) throws(Release.Server.Cause) -> Swift.String

                func run(
                    _ program: Package.Product.Name,
                    _ arguments: [Swift.String],
                    in image: OCI.Distribution.Reference,
                    platform: OCI.Image.Platform,
                    environment: [Environment.Name: Swift.String],
                    reaching reach: Release.Server.Engine.Reach
                ) throws(Release.Server.Cause) -> Swift.String

                func address(of container: Release.Server.Engine.Name, port: IETF.RFC.`3986`.URI.Port) -> IETF.RFC.`3986`.URI.Authority?

                func state(of container: Release.Server.Engine.Name) -> Release.Server.Container.State

                func log(of container: Release.Server.Engine.Name, lines: Cardinal) -> Swift.String

                func remove(_ containers: [Release.Server.Engine.Name], network: Release.Server.Engine.Name)
            }
        }
    }
#endif
