#if App
    import Release_App

    extension Release.App {
        static let example = try! Release.App(
            identifier: "example",
            name: "Example",
            team: "TEAM000000",
            distribution: .direct(.example),
            bundle: "com.example.app",
            summary: "An example."
        )

        static func listed(_ platforms: [Release.App.Store.Platform] = [.macOS, .iOS]) -> Self {
            try! Release.App(
                identifier: "listed",
                name: "Listed",
                team: "TEAM000000",
                distribution: .store(.init(platforms: platforms)),
                bundle: "com.example.listed",
                summary: "Listed."
            )
        }
    }

    extension Release.App.Direct {
        static let example = try! Release.App.Direct(
            identifier: "example",
            name: "Example",
            sandbox: .off,
            keychain: "com.example.licensing.example",
            zap: ["~/Library/Application Support/Example"],
            site: .init(
                url: try! IETF.RFC.`3986`.URI("https://example.com/example"),
                downloads: "public/example",
                product: "Sources/Example.md",
                pages: ["Sources/index.md"],
                requirements: "Sources/example/requirements.json",
                claims: "Sources/example/claims.toml",
                notices: "Sources/example/acknowledgements.md",
                updates: "?ref=update"
            )
        )
    }

    extension Version.Tools {
        static func v(_ text: Swift.String) -> Self { Self(parsing: text)! }
    }

    extension ISO.`8601`.CalendarDate {
        static func d(_ text: Swift.String) -> Self { Self(extended: text)! }
    }

    extension Release.App.Build {
        static func of(
            _ app: Release.App = .example,
            _ version: Swift.String = "1.0",
            _ day: Swift.String = "2026-11-01",
            fixes: Swift.String? = nil,
            released: [Swift.String] = []
        ) -> Self? {
            Self(app: app, version: .v(version), day: .d(day), fixes: fixes.map { .d($0) }, released: released)
        }
    }

    extension Release.App.Signing.Signature {
        static let good = Self(authority: "Developer ID Application: Example (TEAM000000)", team: "TEAM000000", runtime: true, timestamped: true, entitlements: [])
    }
#endif
