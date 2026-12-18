#if App
    extension Release.App.Build {
        public enum Kind: Sendable, Equatable {
            case feature

            case fix
        }
    }
#endif
