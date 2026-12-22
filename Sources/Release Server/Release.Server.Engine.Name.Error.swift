#if Server
    extension Release.Server.Engine.Name {
        public enum Error: Swift.Error, Sendable, Hashable {
            case invalid(Swift.String)
        }
    }
#endif
