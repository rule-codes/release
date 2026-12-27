#if Server
    extension Release.Server.Engine.Name {
        enum Role: Swift.String {
            case network = ""
            case database = "-database"
            case server = "-server"
            case before = "-before"
        }
    }
#endif
