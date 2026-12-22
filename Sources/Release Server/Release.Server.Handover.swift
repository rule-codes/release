#if Server
    extension Release.Server {
        public struct Handover: Sendable, Hashable {
            public let commit: Git.Object.ID
            public let said: Swift.String

            public init(commit: Git.Object.ID, said: Swift.String) {
                self.commit = commit
                self.said = said
            }
        }
    }
#endif
