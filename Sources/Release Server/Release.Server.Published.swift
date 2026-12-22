#if Server
    extension Release.Server {
        public enum Published: Sendable, Equatable {
            case committed(Git.Object.ID)

            case unchanged

            case tokenless
        }
    }
#endif
