#if Command
    import Git
    package import Release_Server

    extension Release.Server.Command {
        package enum Order: Equatable {
            case release(Release.Server.Mode, migrating: [Release.Server.Migration])
            case rollback
            case backup
            case restore(Git.Object.ID?)
            case update
        }
    }

    extension Release.Server.Command.Order {
        var renews: Swift.Bool {
            switch self {
            case .release(.founder, _), .rollback, .backup: false
            case .release, .restore, .update: true
            }
        }
    }
#endif
