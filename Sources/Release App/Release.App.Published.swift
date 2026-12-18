#if App
    extension Release.App {
        public struct Published: Sendable, Equatable {
            public let version: Version.Tools

            public let build: Swift.String

            public init(version: Version.Tools, build: Swift.String) {
                self.version = version
                self.build = build
            }
        }
    }
#endif
