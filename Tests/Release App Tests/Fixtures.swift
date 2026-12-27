#if App
    import Release_App

    extension Release.App {
        static let example: Release.App = {
            do throws(Release.App.Failure) {
                return try Release.App(
                    identifier: "example",
                    name: "Example",
                    team: "TEAM000000",
                    distribution: .direct(.example),
                    bundle: "com.example.app",
                    summary: "An example."
                )
            } catch { fatalError("\(error)") }
        }()

        static func listed(_ platforms: [Release.App.Store.Platform] = [.macOS, .iOS]) -> Self {
            do throws(Release.App.Failure) {
                return try Release.App(
                    identifier: "listed",
                    name: "Listed",
                    team: "TEAM000000",
                    distribution: .store(.init(platforms: platforms)),
                    bundle: "com.example.listed",
                    summary: "Listed."
                )
            } catch { fatalError("\(error)") }
        }
    }

    extension Release.App {
        static func sold(
            at url: Swift.String = "https://example.com/example",
            named name: Swift.String = "Example",
            sandbox: Release.App.Direct.Sandbox = .off,
            updates: Swift.String = ""
        ) throws -> Release.App {
            let site = Release.App.Direct.example.site
            let sold = try Release.App.Direct(
                identifier: "example",
                name: "Example",
                sandbox: sandbox,
                keychain: "com.example",
                zap: [],
                site: .init(
                    url: IETF.RFC.`3986`.URI(url),
                    downloads: site.downloads,
                    product: site.product,
                    pages: site.pages,
                    requirements: site.requirements,
                    claims: site.claims,
                    notices: site.notices,
                    updates: updates
                )
            )
            return Release.App(
                identifier: "example",
                name: name,
                team: "TEAM000000",
                distribution: .direct(sold),
                bundle: "com.example.app",
                summary: "An example.",
                unlicensed: ["own": .own, "open": .pending("asked for on 1 May")],
                host: "Hosts/Example",
                workspace: "Example.xcworkspace",
                scheme: "Example",
                settings: "Hosts/Example/Example.xcodeproj/project.xcproj",
                proofs: ["thing"]
            )
        }
    }

    extension Release.App.Direct {
        static let example: Release.App.Direct = {
            let url: IETF.RFC.`3986`.URI
            do throws(IETF.RFC.`3986`.Error) {
                url = try IETF.RFC.`3986`.URI("https://example.com/example")
            } catch { fatalError("\(error)") }
            do throws(Release.App.Failure) {
                return try Release.App.Direct(
                    identifier: "example",
                    name: "Example",
                    sandbox: .off,
                    keychain: "com.example.licensing.example",
                    zap: ["~/Library/Application Support/Example"],
                    site: .init(
                        url: url,
                        downloads: "public/example",
                        product: "Sources/Example.md",
                        pages: ["Sources/index.md"],
                        requirements: "Sources/example/requirements.json",
                        claims: "Sources/example/claims.toml",
                        notices: "Sources/example/acknowledgements.md",
                        updates: "?ref=update"
                    )
                )
            } catch { fatalError("\(error)") }
        }()
    }

    extension Version.Tools {
        static func v(_ text: Swift.String) -> Self {
            guard let value = Self(parsing: text) else { fatalError("\(text)") }
            return value
        }
    }

    extension ISO.`8601`.`1`.CalendarDate {
        static func d(_ text: Swift.String) -> Self {
            guard let value = Self(extended: text) else { fatalError("\(text)") }
            return value
        }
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
