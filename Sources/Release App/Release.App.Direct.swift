#if App
    extension Release.App {
        public struct Direct: Sendable, Equatable {
            public let sandbox: Sandbox

            public let keychain: Swift.String

            public let zap: [Swift.String]

            public let site: Site

            public let notary: Swift.String

            public let command: Swift.String

            public let helper: Path::Path

            public let acknowledgements: Path::Path

            public init(
                sandbox: Sandbox,
                keychain: Swift.String,
                zap: [Swift.String],
                site: Site,
                notary: Swift.String,
                command: Swift.String,
                helper: Path::Path,
                acknowledgements: Path::Path
            ) {
                self.sandbox = sandbox
                self.keychain = keychain
                self.zap = zap
                self.site = site
                self.notary = notary
                self.command = command
                self.helper = helper
                self.acknowledgements = acknowledgements
            }
        }
    }

    extension Release.App.Direct {
        public init(
            identifier: Swift.String,
            name: Swift.String,
            sandbox: Sandbox,
            keychain: Swift.String,
            zap: [Swift.String],
            site: Site,
            leaf: Swift.String? = nil
        ) throws(Release.App.Failure) {
            let prefix = leaf.map { "\($0)/" } ?? ""

            self.init(
                sandbox: sandbox,
                keychain: keychain,
                zap: zap,
                site: site,
                notary: identifier,
                command: identifier,
                helper: try Release.App.path("Contents/Helpers/\(identifier)"),
                acknowledgements: try Release.App.path("\(prefix)Hosts/\(name)/\(name)/Acknowledgements.txt")
            )
        }
    }
#endif
