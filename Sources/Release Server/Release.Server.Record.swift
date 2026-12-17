#if Server
    extension Release.Server {
        public enum Record: Sendable, Equatable {
            case recorded

            case moved(Git.Object.ID)

            case refused(Release.Server.Cause)
        }
    }
#endif
