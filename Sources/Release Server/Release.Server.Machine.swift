#if Server
    extension Release.Server {
        public struct Machine: Sendable {
            public let source: Source
            public let builder: Builder
            public let registry: Registry
            public let engine: Engine
            public let web: Web
            public let host: Host
            public let queue: Queue
            public let pause: @Sendable (Swift.Duration) async -> Void
            public let log: @Sendable (Swift.String) -> Void
            public let elapsed: @Sendable () -> Swift.Duration
            public let gate: Gate?

            public init(
                source: Source,
                builder: Builder,
                registry: Registry,
                engine: Engine,
                web: Web,
                host: Host,
                queue: Queue,
                pause: @escaping @Sendable (Swift.Duration) async -> Void,
                log: @escaping @Sendable (Swift.String) -> Void,
                elapsed: @escaping @Sendable () -> Swift.Duration = { .zero },
                gate: Gate? = nil
            ) {
                self.source = source
                self.builder = builder
                self.registry = registry
                self.engine = engine
                self.web = web
                self.host = host
                self.queue = queue
                self.pause = pause
                self.log = log
                self.elapsed = elapsed
                self.gate = gate
            }
        }
    }
#endif
