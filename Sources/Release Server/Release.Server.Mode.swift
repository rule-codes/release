#if Server
    extension Release.Server {
        public enum Mode: Sendable, Equatable {
            case normal

            case dry

            case without([Package.Resolution.Reference.Identity])

            case founder(newest: [Package.Resolution.Reference.Identity])
        }
    }

    extension Release.Server.Mode {
        var held: [Package.Resolution.Reference.Identity] {
            if case .without(let identities) = self { return identities }
            return []
        }

        var founder: Swift.Bool {
            if case .founder = self { return true }
            return false
        }
    }
#endif
