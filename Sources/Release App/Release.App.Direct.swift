#if App
    import Product_Macro
    extension Release.App {
        @Memberwise
        public struct Direct: Sendable, Hashable {
            public let sandbox: Sandbox

            public let keychain: Swift.String

            public let zap: [Swift.String]

            public let site: Site

            public let notary: Swift.String

            public let command: Swift.String

            public let helper: Path::Path

            public let acknowledgements: Path::Path

            public let sbom: Path::Path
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
                acknowledgements: try Release.App.path("\(prefix)Hosts/\(name)/\(name)/Acknowledgements.txt"),
                sbom: try Release.App.path("\(prefix)Hosts/\(name)/sbom.cdx.json")
            )
        }
    }
#endif
