#if App
    extension Release.App.Signing {
        public enum Keeping: Sendable, Equatable {
            case nothing

            case bundle
        }
    }
#endif
