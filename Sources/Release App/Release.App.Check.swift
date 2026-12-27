#if App
    import IETF_RFC_4648

    extension Release.App {
        public struct Check: Sendable, Hashable {
            public let rule: Rule

            public let failure: Swift.String?

            public init(rule: Rule, failure: Swift.String?) {
                self.rule = rule
                self.failure = failure
            }
        }
    }

    extension Release.App.Check {

        public static func all(_ app: Release.App, _ facts: Facts) -> [Self] {
            Release.App.Rule.applying(to: app.distribution).map { rule in Self(rule: rule, failure: failure(app, rule, facts)) }
        }

        static func failure(_ app: Release.App, _ rule: Release.App.Rule, _ facts: Facts) -> Swift.String? {
            switch rule {
            case .feed:
                app.direct.flatMap { direct in of(facts.info) { feed($0["SUFeedURL"], declared: direct.site.feed) } }

            case .signedFeed:
                of(facts.info) { $0.flag("SURequireSignedFeed") ? nil : "SURequireSignedFeed is not true" }

            case .verifyBeforeExtraction:
                of(facts.info) { $0.flag("SUVerifyUpdateBeforeExtraction") ? nil : "SUVerifyUpdateBeforeExtraction is not true" }

            case .publicKey:
                of(facts.info) { key($0["SUPublicEDKey"]) }

            case .hardenedRuntime:
                of(facts.settings) { $0["ENABLE_HARDENED_RUNTIME"] == "YES" ? nil : "ENABLE_HARDENED_RUNTIME is not YES" }

            case .sandbox:
                of(facts.settings) { sandbox($0["ENABLE_APP_SANDBOX"] ?? "unset", app.distribution) }

            case .team:
                of(facts.settings) { team($0["DEVELOPMENT_TEAM"] ?? "unset", app.team) }

            case .bundle:
                of(facts.settings) { bundle($0["PRODUCT_BUNDLE_IDENTIFIER[config=Release]"] ?? $0["PRODUCT_BUNDLE_IDENTIFIER"] ?? "unset", app.bundle) }

            case .deploymentTarget:
                of(facts.settings) { failure(deployment: $0["MACOSX_DEPLOYMENT_TARGET"], package: facts.platform) }

            case .version:
                of(facts.settings) { settings in
                    settings["MARKETING_VERSION"] == nil
                        ? "MARKETING_VERSION is unset" : settings["CURRENT_PROJECT_VERSION"] == nil ? "CURRENT_PROJECT_VERSION is unset" : nil
                }

            case .resolved:
                facts.resolved ? nil : "Package.resolved is missing"

            case .workspaceResolved:
                facts.workspace

            case .claims:
                facts.claims
            }
        }

        private static func of(_ info: Release.App.Info?, _ failure: (Release.App.Info) -> Swift.String?) -> Swift.String? {
            guard let info else { return "Info.plist could not be read" }
            return failure(info)
        }

        private static func of(
            _ settings: [Swift.String: Swift.String]?,
            _ failure: ([Swift.String: Swift.String]) -> Swift.String?
        ) -> Swift.String? {
            guard let settings else { return "the project's build settings could not be read" }
            return failure(settings)
        }

        private static func feed(_ found: Swift.String?, declared feed: Swift.String) -> Swift.String? {
            found == feed && feed.hasPrefix("https://") ? nil : "SUFeedURL is \(found ?? "missing"), not \(feed)"
        }

        private static func key(_ text: Swift.String?) -> Swift.String? {
            text.flatMap { IETF.RFC.`4648`.Base64.decode($0) }?.count == 32 ? nil : "SUPublicEDKey is missing or not a base64 32-byte key"
        }

        private static func sandbox(_ found: Swift.String, _ distribution: Release.App.Distribution) -> Swift.String? {
            let expected: Swift.String
            switch distribution {
            case .direct(let direct):
                expected = direct.sandbox == .on ? "YES" : "NO"

            case .store(let store):
                guard store.platforms.contains(.macOS) else { return nil }
                expected = "YES"
            }
            return found == expected ? nil : "ENABLE_APP_SANDBOX is \(found), its distribution says \(expected)"
        }

        private static func team(_ found: Swift.String, _ team: Swift.String) -> Swift.String? {
            found == team ? nil : "DEVELOPMENT_TEAM is \(found), not \(team)"
        }

        private static func bundle(_ found: Swift.String, _ bundle: Swift.String) -> Swift.String? {
            found == bundle ? nil : "PRODUCT_BUNDLE_IDENTIFIER is \(found), not \(bundle)"
        }

        static func failure(deployment target: Swift.String?, package: Swift.String?) -> Swift.String? {
            guard let target else { return "MACOSX_DEPLOYMENT_TARGET is unset" }
            guard let package else { return "Package.swift could not be read or declares no macOS platform" }
            guard Release.App.Project.version(target) != Release.App.Project.version(package) else { return nil }
            return "MACOSX_DEPLOYMENT_TARGET is \(target), but Package.swift declares macOS \(package), which every "
                + "dependency is held to; set the host project's target to \(package)"
        }
    }
#endif
