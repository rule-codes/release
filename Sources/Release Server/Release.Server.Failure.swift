#if Server
    extension Release.Server {
        public enum Failure: Swift.Error, Sendable, Equatable {
            case unfetched(String)

            case unresolved(String)

            case untested(String)

            case unbuilt(String)

            case unchecked(String)

            case unpushed(String)

            case unhealthy(image: String, previous: String?)

            case replaced(String)
        }
    }
#endif
