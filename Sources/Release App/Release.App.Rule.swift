#if App
    extension Release.App {
        public enum Rule: Swift.String, Sendable, Equatable, CaseIterable {
            case feed = "appcast is the declared https feed"
            case signedFeed = "appcast must be signed (SURequireSignedFeed)"
            case verifyBeforeExtraction = "updates verified before extraction"
            case publicKey = "SUPublicEDKey is a 32-byte EdDSA key"
            case hardenedRuntime = "hardened runtime"
            case sandbox = "App Sandbox matches the distribution"
            case team = "signed by the app's team"
            case deploymentTarget = "deployment target is the package's macOS"
            case workspaceResolved = "the workspace builds the committed Package.resolved"
            case claims = "claims.toml states each public claim and the tests that prove it"
            case bundle = "the release build's bundle identifier is the app's"
            case version = "the project states its version and build"
        }
    }

    extension Release.App.Rule: CustomStringConvertible {
        public var description: Swift.String { rawValue }
    }

    extension Release.App.Rule {
        public static func applying(to distribution: Release.App.Distribution) -> [Self] {
            switch distribution {
            case .direct:
                [.feed, .signedFeed, .verifyBeforeExtraction, .publicKey, .hardenedRuntime, .sandbox, .team, .deploymentTarget, .workspaceResolved, .claims]

            case .store:
                [.sandbox, .deploymentTarget, .workspaceResolved, .bundle, .version]
            }
        }
    }
#endif
