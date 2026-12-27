#if Server
    extension Release.Server.Engine {
        public enum Reach: Sendable, Equatable {
            case nothing

            case machine
        }
    }
#endif
