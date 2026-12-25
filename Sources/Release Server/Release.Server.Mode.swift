#if Server
    extension Release.Server {
        public enum Mode: Sendable, Hashable {
            case normal

            case dry

            case without([Package.Resolution.Reference.Identity])

            case founder(newest: [Package.Resolution.Reference.Identity])

            case at(Git.Object.ID)

            case back(Git.Object.ID)
        }
    }

    extension Release.Server.Mode {
        var held: [Package.Resolution.Reference.Identity] {
            if case .without(let identities) = self { return identities }
            return []
        }

        var named: Git.Object.ID? {
            switch self {
            case .at(let commit), .back(let commit): commit
            case .normal, .dry, .without, .founder: nil
            }
        }

        var founder: Swift.Bool {
            if case .founder = self { return true }
            return false
        }
    }
#endif
