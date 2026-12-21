#if Server
    extension Release.Server {
        public enum Mode: Sendable, Equatable {
            case normal

            case dry

            case founder(newest: [Package.Resolution.Reference.Identity])
        }
    }

    extension Release.Server.Mode {
        var founder: Swift.Bool {
            if case .founder = self { return true }
            return false
        }
    }
#endif
