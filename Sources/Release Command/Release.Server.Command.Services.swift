#if Command
    public import Release_Server

    extension Release.Server.Command {
        public struct Services: Sendable {
            public let host: Release.Server.Host

            public let registry: Release.Server.Registry

            public let engine: Release.Server.Engine

            public init(host: Release.Server.Host, registry: Release.Server.Registry, engine: Release.Server.Engine) {
                self.host = host
                self.registry = registry
                self.engine = engine
            }
        }
    }
#endif
