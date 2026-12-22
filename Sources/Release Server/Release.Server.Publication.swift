#if Server
    extension Release.Server {
        public struct Publication: Sendable, Equatable {
            public let repository: IETF.RFC.`3986`.URI

            public let branch: Git.Branch

            public let files: [File]

            public let subject: [Swift.String]

            public let token: Keychain.Item

            public init(repository: IETF.RFC.`3986`.URI, branch: Git.Branch = "main", files: [File], subject: [Swift.String], token: Keychain.Item) {
                self.repository = repository
                self.branch = branch
                self.files = files
                self.subject = subject
                self.token = token
            }
        }
    }
#endif
