#if App
    import IETF_RFC_4648

    extension Release.App.Check {
        public struct Facts: Sendable, Hashable {
            public let info: Release.App.Info?

            public let settings: [Swift.String: Swift.String]?

            public let platform: Swift.String?

            public let resolved: Swift.Bool

            public let workspace: Swift.String?

            public let claims: Swift.String?

            public init(
                info: Release.App.Info?,
                settings: [Swift.String: Swift.String]?,
                platform: Swift.String?,
                resolved: Swift.Bool,
                workspace: Swift.String?,
                claims: Swift.String?
            ) {
                self.info = info
                self.settings = settings
                self.platform = platform
                self.resolved = resolved
                self.workspace = workspace
                self.claims = claims
            }
        }
    }
#endif
