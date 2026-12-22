#if Server
    extension Release.Server {

        enum Route: Equatable {
            case pinned
            case own([Package.Resolution.Reference.Identity])
            case all
        }
    }

    extension Release.Server.Route {
        var only: [Package.Resolution.Reference.Identity] {
            if case .own(let identities) = self { return identities }
            return []
        }

        var message: Swift.String { only.isEmpty ? Release.Server.resolution : Release.Server.owned }

        var released: Swift.String {
            switch self {
            case .pinned: "the pins of the last release, not resolved again"
            case .own(let identities): "the newest " + Release.Server.names(identities) + " over the pins of the last release"
            case .all: "every package at its latest, because main holds no pins yet"
            }
        }
    }
#endif
