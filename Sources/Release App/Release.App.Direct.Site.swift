#if App
    import Product_Macro
    extension Release.App.Direct {
        @Memberwise
        public struct Site: Sendable, Hashable {
            public let url: IETF.RFC.`3986`.URI

            public let downloads: Path::Path

            @Default(nil) public let product: Path::Path?

            public let pages: [Path::Path]

            public let requirements: Path::Path

            public let claims: Path::Path

            public let notices: Path::Path

            @Default("") public let probe: Swift.String

            @Default("") public let updates: Swift.String

            @Default("") public let homebrew: Swift.String
        }
    }

    extension Release.App.Direct.Site {
        public var feed: Swift.String { "\(url)/appcast.xml" }

        public var live: Swift.String { "\(url)/appcast.xml\(probe)" }

        public var paths: [Path::Path] {
            var paths: [Path::Path] = []
            for path in [downloads] + pages + [product].compactMap({ $0 }) + [requirements, claims, notices] where !paths.contains(path) {
                paths.append(path)
            }
            return paths
        }

        public func download(_ name: Swift.String, _ version: Version.Tools) -> Swift.String {
            "\(url)/\(name)-\(version).zip"
        }
    }
#endif
