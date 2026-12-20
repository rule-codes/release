#if Server
    extension Release.Server {
        public enum Failure: Swift.Error, Sendable, Equatable {
            case unfetched(Swift.String)

            case unready(Swift.String)

            case stopped(Swift.String)

            case premature(Swift.String)

            case unresolved(Swift.String)

            case untested(Swift.String)

            case unbuilt(Swift.String)

            case unchecked(Swift.String)

            case unpushed(Swift.String)

            case refused(Swift.String)

            case unstarted(commit: Git.Object.ID?, said: Swift.String)

            case undeployed(deployment: Deployment.ID, state: Swift.String, image: OCI.Distribution.Reference, previous: OCI.Distribution.Reference?)

            case unhealthy(image: OCI.Distribution.Reference, previous: OCI.Distribution.Reference?, answer: Swift.String)

            case unanswered(Swift.String)

            case unkept

            case replaced(Swift.String)
        }
    }

    extension Release.Server.Failure {
        public var reason: Swift.String {
            switch self {
            case .unfetched(let said): "the clone could not be made exactly main:\n\(said)"
            case .unready(let said): "a tool of the release is not ready; nothing was built:\n\(said)"
            case .stopped(let said): "stopped before the push: \(said)"
            case .premature(let said): "a release this one depends on is not live yet; nothing was built:\n\(said)"
            case .unresolved(let said): "the dependencies were not resolved:\n\(said)"
            case .untested(let said): "the tests failed; nothing was built into an image:\n\(said)"
            case .unbuilt(let said): "the build failed; nothing was pushed:\n\(said)"
            case .unchecked(let said): "the image failed its check; nothing was pushed:\n\(said)"
            case .unpushed(let said): "the registry refused the image; nothing was deployed:\n\(said)"
            case .refused(let said): "the host refused the image; what ran before still runs:\n\(said)"

            case .unstarted(let commit, let said):
                "the host took commit \(commit.map { "\($0)" } ?? "(none)") twice but started no deployment of it; what ran before still runs. It said:\n\(said)"

            case .undeployed(let deployment, let state, let image, let previous):
                "the host stopped deployment \(deployment) of \(image) in state \(state); what ran before: \(previous.map { "\($0)" } ?? "nothing")"

            case .unhealthy(let image, let previous, let answer):
                "the host runs \(image), but the health address answers \(answer); it stays deployed, because it may have migrated the database. The way back: the backup taken before the release, with \(previous.map { "\($0)" } ?? "no earlier image")"

            case .unanswered(let said): "the deployed server does not answer as its release expects:\n\(said)"

            case .unkept: "no previous good image is kept; a release keeps one once the release after it is healthy"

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
