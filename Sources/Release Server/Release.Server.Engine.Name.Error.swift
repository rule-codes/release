#if Server
    extension Release.Server.Engine.Name {
        public enum Error: Swift.Error, Sendable, Equatable {
            case invalid(Swift.String)
        }
    }
#endif
