#if Server
    extension Release.Server {
        public enum Published: Sendable, Hashable {
            case committed(Git.Object.ID)

            case unchanged

            case tokenless
        }
    }
#endif
