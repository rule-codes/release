#if App
    extension Release.App {
        public enum Unlicensed: Sendable, Hashable {
            case own

            case pending(Swift.String)
        }
    }
#endif
