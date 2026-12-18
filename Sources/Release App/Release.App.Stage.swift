#if App
    extension Release.App {
        public enum Stage: Sendable, Equatable {
            case preparing

            case publishing
        }
    }
#endif
