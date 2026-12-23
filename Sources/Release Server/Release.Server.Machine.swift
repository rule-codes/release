#if Server
    extension Release.Server {
        public struct Machine: Sendable {
            public let source: Source
            public let builder: Builder
            public let registry: Registry
            public let engine: Engine
            public let web: Web
            public let host: Host
            public let publisher: Publisher
            public let queue: Queue
            public let secret: @Sendable (Keychain.Item) throws(Release.Server.Cause) -> Swift.String?
            public let pause: @Sendable (Swift.Duration) async -> Void
            public let log: @Sendable (Swift.String) -> Void
            public let elapsed: @Sendable () -> Swift.Duration

            public init(
                source: Source,
                builder: Builder,
                registry: Registry,
                engine: Engine,
                web: Web,
                host: Host,
                publisher: Publisher,
                queue: Queue,
                secret: @escaping @Sendable (Keychain.Item) throws(Release.Server.Cause) -> Swift.String? = { _ in nil },
                pause: @escaping @Sendable (Swift.Duration) async -> Void,
                log: @escaping @Sendable (Swift.String) -> Void,
                elapsed: @escaping @Sendable () -> Swift.Duration = { .zero }
            ) {
                self.source = source
                self.builder = builder
                self.registry = registry
                self.engine = engine
                self.web = web
                self.host = host
                self.publisher = publisher
                self.queue = queue
                self.secret = secret
                self.pause = pause
                self.log = log
                self.elapsed = elapsed
            }
        }
    }

    extension Release.Server.Machine {
        func ticket() -> Cardinal? {
            let ticket = queue.take()
            if ticket == nil {
                log("no ticket could be taken in the release queue; this release does not wait for others")
            }
            return ticket
        }

        func current(_ ticket: Cardinal?) throws(Release.Server.Failure) {
            guard let ticket, queue.stopped(ticket) else { return }
            throw .replaced("a rollback or a founder release that was started after it")
        }
    }
#endif
