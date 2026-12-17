#if Server
    extension Release.Server.Program {
        package enum Streams: Sendable, Equatable {
            case captured

            case inherited
        }
    }
#endif
