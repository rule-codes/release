#if App
    extension Release.App {
        public enum Distribution: Sendable, Hashable {
            case direct(Direct)

            case store(Store)
        }
    }
#endif
