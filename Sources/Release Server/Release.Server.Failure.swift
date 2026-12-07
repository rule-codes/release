#if Server
    extension Release.Server {
        /// Why a release stopped, and so what it left behind.
        public enum Failure: Swift.Error, Sendable, Equatable {
            /// The clone could not be made or brought to `main`: nothing was built.
            case unfetched(String)

            /// Resolving or committing the resolution failed: nothing was built.
            case unresolved(String)

            /// The binary or the image did not build: nothing was pushed or deployed.
            case unbuilt(String)

            /// The image failed the product's own check: nothing was pushed or deployed.
            case unchecked(String)

            /// The image could not be pushed: nothing was deployed.
            case unpushed(String)

            /// The image was deployed but the server did not become healthy. It stays deployed; nothing was put back,
            /// and the resolution was not pushed to `main`. `previous` is the image that ran before it.
            case unhealthy(image: String, previous: String?)
        }
    }
#endif
