#if Server
    extension Release.Server {
        public enum Goal: Swift.Sendable, Swift.Equatable {
            case image
            case deployment
        }
    }
#endif
