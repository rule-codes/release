#if Server
    extension Release.Server {
        public struct Deployment: Sendable, Equatable {
            public let id: ID
            public let commit: Git.Object.ID
            public let state: State

            public init(id: ID, commit: Git.Object.ID, state: State) {
                self.id = id
                self.commit = commit
                self.state = state
            }
        }
    }

    extension Release.Server.Deployment {
        public typealias ID = Tagged<Release.Server.Deployment, Swift.String>
    }
#endif
