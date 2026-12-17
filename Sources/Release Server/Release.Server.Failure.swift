#if Server
    extension Release.Server {
        public enum Failure: Swift.Error, Sendable, Equatable {
            case unfetched(String)

            case unresolved(String)

            case untested(String)

            case unbuilt(String)

            case unchecked(String)

            case unpushed(String)

            case refused(String)

            case unstarted(commit: String, said: String)

            case undeployed(deployment: String, state: String, image: String, previous: String?)

            case unhealthy(image: String, previous: String?, answer: String)

            case replaced(String)
        }
    }

    extension Release.Server.Failure {
        public var reason: Swift.String {
            switch self {
            case .unfetched(let said): "the clone could not be made exactly main:\n\(said)"
            case .unresolved(let said): "the dependencies were not resolved:\n\(said)"
            case .untested(let said): "the tests failed; nothing was built into an image:\n\(said)"
            case .unbuilt(let said): "the build failed; nothing was pushed:\n\(said)"
            case .unchecked(let said): "the image failed its check; nothing was pushed:\n\(said)"
            case .unpushed(let said): "the registry refused the image; nothing was deployed:\n\(said)"
            case .refused(let said): "the host refused the image; what ran before still runs:\n\(said)"

            case .unstarted(let commit, let said):
                "the host took commit \(commit) twice but started no deployment of it; what ran before still runs. It said:\n\(said)"

            case .undeployed(let deployment, let state, let image, let previous):
                "the host stopped deployment \(deployment) of \(image) in state \(state); what ran before: \(previous ?? "nothing")"

            case .unhealthy(let image, let previous, let answer):
                "the host runs \(image), but the health address answers \(answer); it stays deployed, because it may have migrated the database. The way back: the backup taken before the release, with \(previous ?? "no earlier image")"

            case .replaced(let by): "replaced by \(by)"
            }
        }

        public var falls: Swift.Bool {
            switch self {
            case .unbuilt, .untested: true
            default: false
            }
        }
    }
#endif
