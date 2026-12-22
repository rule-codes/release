#if Server
    extension Release.Server.Publication {
        public struct File: Sendable, Equatable {
            public let path: Git.Path

            public let arguments: [Swift.String]

            public init(path: Git.Path, arguments: [Swift.String]) {
                self.path = path
                self.arguments = arguments
            }
        }
    }
#endif
