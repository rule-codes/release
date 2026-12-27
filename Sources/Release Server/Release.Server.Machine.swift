#if Server
    import Product_Macro
    public import Time
    extension Release.Server {
        @Memberwise
        public struct Machine: Sendable {
            public let source: Source
            public let builder: Builder
            public let registry: Registry
            public let engine: Engine
            public let web: Web
            public let host: Host
            public let publisher: Publisher
            public let queue: Queue
            @Default(Ledger.unknown) public let ledger: Ledger
            @Default(Vault.none) public let vault: Vault
            @Default({ (_: Keychain.Item) throws(Release.Server.Cause) -> Swift.String? in nil }) public let secret: @Sendable (Keychain.Item) throws(Release.Server.Cause) -> Swift.String?
            public let now: @Sendable () -> Time.Instant
            public let pause: @Sendable (Swift.Duration) async -> Void
            public let log: @Sendable (Swift.String) -> Void
            @Default({ () -> Swift.Duration in .zero }) public let elapsed: @Sendable () -> Swift.Duration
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
