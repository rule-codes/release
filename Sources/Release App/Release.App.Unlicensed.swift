#if App
    extension Release.App {
        public enum Unlicensed: Sendable, Equatable {
            case own

            case pending(Swift.String)
        }
    }
#endif
