#if Server
    extension Release.Server.Question {
        public enum Route: Sendable, Equatable {
            case network

            case loopback
        }
    }
#endif
