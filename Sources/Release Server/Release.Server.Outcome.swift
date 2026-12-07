#if Server
    extension Release.Server {
        /// What a healthy release shipped.
        public struct Outcome: Sendable, Equatable {
            /// The product's commit, its resolution included.
            public let commit: String

            /// The image, by its digest.
            public let image: String

            /// The image that ran before it, from the deployment's Dockerfile.
            public let previous: String?

            /// False when the release's resolution commit could not be pushed because `main` moved; the next release
            /// resolves again.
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
