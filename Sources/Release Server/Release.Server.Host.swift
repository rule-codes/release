#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Host: Host.Interface, Sendable {
            public protocol Interface {
                func running() -> Swift.String?

                func deploy(_ image: Swift.String) throws(Release.Server.Cause) -> Release.Server.Handover

                func deployments() throws(Release.Server.Cause) -> [Release.Server.Deployment]
            }
        }
    }

    extension Release.Server {
        public struct Handover: Sendable, Equatable {
            public let commit: Swift.String
            public let said: Swift.String

            public init(commit: Swift.String, said: Swift.String) {
                self.commit = commit
                self.said = said
            }
        }

        public struct Deployment: Sendable, Equatable {
            public let id: Swift.String
            public let commit: Swift.String
            public let state: State

            public init(id: Swift.String, commit: Swift.String, state: State) {
                self.id = id
                self.commit = commit
                self.state = state
            }

            public enum State: Sendable, Equatable {
                case working

                case running

                case failed(Swift.String)
            }
        }
    }
#endif
