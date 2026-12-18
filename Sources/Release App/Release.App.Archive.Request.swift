#if App
    extension Release.App.Archive {
        public struct Request: Sendable, Equatable {
            public let workspace: Path::Path

            public let scheme: Swift.String

            public let platform: Release.App.Store.Platform?

            public let team: Swift.String?

            public let archive: Path::Path

            public let derived: Path::Path?

            public init(
                workspace: Path::Path,
                scheme: Swift.String,
                platform: Release.App.Store.Platform? = nil,
                team: Swift.String? = nil,
                archive: Path::Path,
                derived: Path::Path? = nil
            ) {
                self.workspace = workspace
                self.scheme = scheme
                self.platform = platform
                self.team = team
                self.archive = archive
                self.derived = derived
            }
        }
    }
#endif
