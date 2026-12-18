#if App
    extension Release.App.Store {
        public enum Platform: Swift.String, Sendable, Equatable, CaseIterable {
            case macOS

            case iOS
        }
    }

    extension Release.App.Store.Platform {
        public var destination: Swift.String { "generic/platform=\(rawValue)" }

        public var info: Path::Path {
            switch self {
            case .macOS: "Contents/Info.plist"
            case .iOS: "Info.plist"
            }
        }
    }
#endif
