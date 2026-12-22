#if Command
    extension Release.Server.Command {
        package enum Order: Equatable {
            case release(Release.Server.Mode)
            case rollback
            case update
        }
    }

    extension Release.Server.Command.Order {
        var renews: Swift.Bool {
            switch self {
            case .release(.founder), .rollback: false
            case .release, .update: true
            }
        }
    }
#endif
