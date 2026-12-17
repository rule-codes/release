#if Server
    extension Release.Server.Outcome {
        public enum Pins: Sendable, Equatable {
            case recorded

            case unrecorded
        }
    }
#endif
