#if Server
    extension Release.Server {
        public struct Outcome: Sendable, Equatable {
            public let commit: String

            public let image: String

            public let previous: String?

            public let recorded: Bool

            public init(commit: String, image: String, previous: String?, recorded: Bool) {
                self.commit = commit
                self.image = image
                self.previous = previous
                self.recorded = recorded
            }
        }
    }
#endif
