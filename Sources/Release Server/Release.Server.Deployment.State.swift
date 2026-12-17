#if Server
    extension Release.Server.Deployment {
        public enum State: Sendable, Equatable {
            case working

            case running

            case failed(Swift.String)
        }
    }
#endif
