#if Server
    extension Release.Server {
        /// What a command a release ran left: its exit status and the text it wrote to standard output and standard
        /// error.
        public struct Output: Sendable, Equatable {
            public let status: Int32
            public let output: Swift.String
            public let error: Swift.String

            public init(status: Int32, output: Swift.String, error: Swift.String) {
                self.status = status
                self.output = output
                self.error = error
            }
        }
    }
#endif
