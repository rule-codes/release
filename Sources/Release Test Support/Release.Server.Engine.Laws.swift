#if Server
    public import Release_Server

    extension Release.Server.Engine {
        public enum Laws {}
    }

    extension Release.Server.Engine.Laws {
        public static func lifetime(_ engine: Release.Server.Engine, _ container: Release.Server.Container) throws(Release.Server.Cause) -> Swift.Bool {
            engine.remove([container.name], network: container.network)
            for _ in 0..<2 {
                guard engine.state(of: container.name) == .stopped else { return false }
                try engine.network(container.network)
                try engine.start(container)
                guard engine.state(of: container.name) == .running else { return false }
                engine.remove([container.name], network: container.network)
            }
            return engine.state(of: container.name) == .stopped
        }

        public static func execution(
            _ engine: Release.Server.Engine,
            _ arguments: [Swift.String],
            in container: Release.Server.Container
        ) throws(Release.Server.Cause) -> Swift.Bool {
            engine.remove([container.name], network: container.network)
            try engine.network(container.network)
            try engine.start(container)
            defer { engine.remove([container.name], network: container.network) }
            _ = try engine.execute(arguments, in: container.name)
            engine.remove([container.name], network: container.network)
            do throws(Release.Server.Cause) {
                _ = try engine.execute(arguments, in: container.name)
                return false
            } catch {
                return true
            }
        }
    }
#endif
