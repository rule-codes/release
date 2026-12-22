#if Server
    extension Release.Server.Deployment {
        public enum State: Sendable, Hashable {
            case working

            case running

            case failed(Swift.String)
        }
    }
#endif
