#if Server
    extension Release.Server {
        public enum Record: Sendable, Hashable {
            case recorded

            case moved(Git.Object.ID)

            case refused(Release.Server.Cause)
        }
    }
#endif
