#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Engine: Engine.Interface, Sendable {
            public protocol Interface {
                func network(_ name: Release.Server.Engine.Name) throws(Release.Server.Cause)

                func start(_ container: Release.Server.Container) throws(Release.Server.Cause)

                func execute(_ arguments: [Swift.String], in container: Release.Server.Engine.Name) throws(Release.Server.Cause)

                func address(of container: Release.Server.Engine.Name, port: IETF.RFC.`3986`.URI.Port) -> IETF.RFC.`3986`.URI.Authority?

                func state(of container: Release.Server.Engine.Name) -> Release.Server.Container.State

                func stack(of container: Release.Server.Engine.Name) -> Cardinal?

                func log(of container: Release.Server.Engine.Name, lines: Cardinal) -> Swift.String

                func remove(_ containers: [Release.Server.Engine.Name], network: Release.Server.Engine.Name)
            }
        }
    }
#endif
