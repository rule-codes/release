#if App
    import IETF_RFC_4648

    extension Release.App {
        public struct Check: Sendable, Equatable {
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
            case .feed, .signedFeed, .verifyBeforeExtraction, .publicKey:
                guard let info = facts.info else { return "Info.plist could not be read" }
                return failure(app, rule, info: info)

            case .hardenedRuntime, .sandbox, .team, .bundle:
                guard let settings = facts.settings else { return "the project's build settings could not be read" }
                return failure(app, rule, settings: settings)

            case .deploymentTarget:
                guard let settings = facts.settings else { return "the project's build settings could not be read" }
                return failure(deployment: settings["MACOSX_DEPLOYMENT_TARGET"], package: facts.platform)

            case .resolved:
                return facts.resolved ? nil : "Package.resolved is missing"

            case .workspaceResolved:
                return facts.workspace

            case .claims:
                return facts.claims

            case .version:
                guard let settings = facts.settings else { return "the project's build settings could not be read" }
                guard settings["MARKETING_VERSION"] != nil else { return "MARKETING_VERSION is unset" }
                return settings["CURRENT_PROJECT_VERSION"] == nil ? "CURRENT_PROJECT_VERSION is unset" : nil
            }
        }

        static func failure(_ app: Release.App, _ rule: Release.App.Rule, info: Release.App.Info) -> Swift.String? {
            switch rule {
            case .feed:
                let found = info["SUFeedURL"]
                let feed = app.direct?.site.feed ?? "no feed"
                return found == feed && feed.hasPrefix("https://") ? nil : "SUFeedURL is \(found ?? "missing"), not \(feed)"

            case .signedFeed:
                return info.flag("SURequireSignedFeed") ? nil : "SURequireSignedFeed is not true"

            case .verifyBeforeExtraction:
                return info.flag("SUVerifyUpdateBeforeExtraction") ? nil : "SUVerifyUpdateBeforeExtraction is not true"

            case .publicKey:
                let key = info["SUPublicEDKey"].flatMap { IETF.RFC.`4648`.Base64.decode($0) }
                return key?.count == 32 ? nil : "SUPublicEDKey is missing or not a base64 32-byte key"

            default:
                return nil
            }
        }

        static func failure(_ app: Release.App, _ rule: Release.App.Rule, settings: [Swift.String: Swift.String]) -> Swift.String? {
            switch rule {
            case .hardenedRuntime:
                return settings["ENABLE_HARDENED_RUNTIME"] == "YES" ? nil : "ENABLE_HARDENED_RUNTIME is not YES"

            case .sandbox:
                let expected: Swift.String
                switch app.distribution {
                case .direct(let direct):
                    expected = direct.sandbox == .on ? "YES" : "NO"

                case .store(let store):
                    guard store.platforms.contains(.macOS) else { return nil }
                    expected = "YES"
                }
                let found = settings["ENABLE_APP_SANDBOX"] ?? "unset"
                return found == expected ? nil : "ENABLE_APP_SANDBOX is \(found), its distribution says \(expected)"

            case .team:
                let found = settings["DEVELOPMENT_TEAM"] ?? "unset"
                return found == app.team ? nil : "DEVELOPMENT_TEAM is \(found), not \(app.team)"

            case .bundle:
                let found = settings["PRODUCT_BUNDLE_IDENTIFIER[config=Release]"] ?? settings["PRODUCT_BUNDLE_IDENTIFIER"] ?? "unset"
                return found == app.bundle ? nil : "PRODUCT_BUNDLE_IDENTIFIER is \(found), not \(app.bundle)"

            default:
                return nil
            }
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
