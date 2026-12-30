#if Server
    extension Release.Server.Page {
        public enum Kit: Sendable, Hashable {
            case full

            case embedded
        }
    }

    extension Release.Server.Page.Kit {
        public func sdk(_ toolchain: Release.Server.Toolchain) -> Swift.String {
            switch self {
            case .full: "swift-\(toolchain.version)-RELEASE_wasm"
            case .embedded: "swift-\(toolchain.version)-RELEASE_wasm-embedded"
            }
        }

        public var optimizing: [Swift.String] {
            switch self {
            case .full: []
            case .embedded: ["-Xswiftc", "-Osize"]
            }
        }
    }
#endif
