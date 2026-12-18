#if App
    extension Release {
        public struct App: Sendable, Equatable {
            public let identifier: Swift.String

            public let name: Swift.String

            public let team: Swift.String

            public let distribution: Distribution

            public let bundle: Swift.String

            public let summary: Swift.String

            public let unlicensed: [Package.Dependency.Evaluation.Identity: Unlicensed]

            public let host: Path::Path

            public let workspace: Path::Path

            public let scheme: Swift.String

            public let settings: Path::Path

            public let versioned: [Path::Path]

            public let tests: [Swift.String]

            public let proofs: [Path::Path]

            public let claims: Path::Path

            public init(
                identifier: Swift.String,
                name: Swift.String,
                team: Swift.String,
                distribution: Distribution,
                bundle: Swift.String,
                summary: Swift.String,
                unlicensed: [Package.Dependency.Evaluation.Identity: Unlicensed],
                host: Path::Path,
                workspace: Path::Path,
                scheme: Swift.String,
                settings: Path::Path,
                versioned: [Path::Path]? = nil,
                tests: [Swift.String] = ["swift", "test"],
                proofs: [Path::Path] = [],
                claims: Path::Path = "claims.toml"
            ) {
                self.identifier = identifier
                self.name = name
                self.team = team
                self.distribution = distribution
                self.bundle = bundle
                self.summary = summary
                self.unlicensed = unlicensed
                self.host = host
                self.workspace = workspace
                self.scheme = scheme
                self.settings = settings
                self.versioned = versioned ?? [settings]
                self.tests = tests
                self.proofs = proofs
                self.claims = claims
            }
        }
    }

    extension Release.App {
        public init(
            identifier: Swift.String,
            name: Swift.String,
            team: Swift.String,
            distribution: Distribution,
            bundle: Swift.String,
            summary: Swift.String,
            unlicensed: [Package.Dependency.Evaluation.Identity: Unlicensed] = [:]
        ) throws(Release.App.Failure) {
            let host = try Release.App.path("Hosts/\(name)")
            try self.init(
                identifier: identifier,
                name: name,
                team: team,
                distribution: distribution,
                bundle: bundle,
                summary: summary,
                unlicensed: unlicensed,
                host: host,
                workspace: Release.App.path("\(name).xcworkspace"),
                scheme: name,
                settings: Release.App.path("Hosts/\(name)/\(name).xcodeproj/project.xcproj")
            )
        }

        public var direct: Direct? {
            guard case .direct(let direct) = distribution else { return nil }
            return direct
        }

        public var store: Store? {
            guard case .store(let store) = distribution else { return nil }
            return store
        }

        public static func path(_ text: Swift.String) throws(Release.App.Failure) -> Path::Path {
            do throws(Path::Path.Error) {
                return try Path::Path(validating: text)
            } catch {
                throw .init("\(text) names no path: \(error)")
            }
        }
    }
#endif
