#if Command
    extension Release.Server.Command {
        package enum Order: Equatable {
            case release(Release.Server.Mode)
            case rollback
            case update
        }
    }
#endif
