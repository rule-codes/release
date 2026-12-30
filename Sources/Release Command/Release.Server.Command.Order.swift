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
            case freeze(Release.Server.Database.Schema)
            case thaw(Release.Server.Database.Schema)
            case move(Release.Server.Database.Schema, to: Release.Server.Database.Schema)
            case copy(Release.Server.Database.Schema, to: Release.Server.Database.Schema)
            case rename(Release.Server.Database.Schema, to: Release.Server.Database.Schema)
            case compare(Release.Server.Database.Schema, with: Release.Server.Database.Schema)
        }
    }

    extension Release.Server.Command.Order {
        var renews: Swift.Bool {
            switch self {
            case .release(.founder, _), .rollback, .backup, .freeze, .thaw, .move, .copy, .rename, .compare: false
            case .release, .restore, .update: true
            }
        }
    }
#endif
