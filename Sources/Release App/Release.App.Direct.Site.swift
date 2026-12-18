#if App
    extension Release.App.Direct {
        public struct Site: Sendable, Equatable {
            public let url: IETF.RFC.`3986`.URI

            public let downloads: Path::Path

            public let product: Path::Path

            public let pages: [Path::Path]

            public let requirements: Path::Path

            public let claims: Path::Path

            public let notices: Path::Path

            public let probe: Swift.String

            public let updates: Swift.String

            public let homebrew: Swift.String

            public init(
                url: IETF.RFC.`3986`.URI,
                downloads: Path::Path,
                product: Path::Path,
                pages: [Path::Path],
                requirements: Path::Path,
                claims: Path::Path,
                notices: Path::Path,
                probe: Swift.String = "",
                updates: Swift.String = "",
                homebrew: Swift.String = ""
            ) {
                self.url = url
                self.downloads = downloads
                self.product = product
                self.pages = pages
                self.requirements = requirements
                self.claims = claims
                self.notices = notices
                self.probe = probe
                self.updates = updates
                self.homebrew = homebrew
            }
        }
    }

    extension Release.App.Direct.Site {
        public var feed: Swift.String { "\(url)/appcast.xml" }

        public var live: Swift.String { "\(url)/appcast.xml\(probe)" }

        public func download(_ name: Swift.String, _ version: Version.Tools) -> Swift.String {
            "\(url)/\(name)-\(version).zip"
        }
    }
#endif
