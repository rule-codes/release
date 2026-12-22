#if App
    extension Release.App.Archive {
        public enum Method: Sendable, Hashable {
            case developerID

            case appStore(team: Swift.String)
        }
    }
#endif
