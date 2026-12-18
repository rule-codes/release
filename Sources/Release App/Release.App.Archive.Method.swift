#if App
    extension Release.App.Archive {
        public enum Method: Sendable, Equatable {
            case developerID

            case appStore(team: Swift.String)
        }
    }
#endif
