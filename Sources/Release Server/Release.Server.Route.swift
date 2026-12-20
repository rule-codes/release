#if Server
    extension Release.Server {

        enum Route: Equatable {
            case pinned
            case own([Package.Resolution.Reference.Identity])
            case all

            var only: [Package.Resolution.Reference.Identity] {
                if case .own(let identities) = self { return identities }
                return []
            }

            var released: Swift.String {
                switch self {
                case .pinned: "the pins of the last release, not resolved again"
                case .own(let identities): "the newest " + Release.Server.names(identities) + " over the pins of the last release"
                case .all: "every package at its latest"
                }
            }

            var described: Swift.String {
                switch self {
                case .pinned: "the pins of the last release, not resolved again"
                case .own(let identities): "the pins of the last release with the newest " + Release.Server.names(identities)
                case .all: "every package at its latest"
                }
            }
        }
    }
#endif
