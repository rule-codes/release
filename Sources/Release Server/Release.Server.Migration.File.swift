#if Server
    extension Release.Server.Migration {
        public struct File: Sendable, Hashable {
            public let path: Git.Path

            public let migrations: [Release.Server.Migration]

            public init(path: Git.Path, text: Swift.String) {
                self.path = path
                self.migrations = text.split(whereSeparator: \.isNewline)
                    .map { $0.trimming(where: \.isWhitespace) }
                    .filter { !$0.isEmpty }
                    .map { Release.Server.Migration($0) }
            }
        }
    }

    extension Release.Server.Migration.File {
        public static let name = "Migrating.txt"
    }
#endif
