#if Server
    extension Release.Server.Container {
        public enum State: Sendable, Equatable {
            case running

            case stopped
        }
    }
#endif
