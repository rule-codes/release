#if App
    extension Release.App {
        public enum Distribution: Sendable, Equatable {
            case direct(Direct)

            case store(Store)
        }
    }
#endif
