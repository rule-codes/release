#if Server
    extension Release.Server {
        public enum Failure: Swift.Error, Sendable, Hashable {
            case unfetched(Swift.String)

            case stopped(Swift.String)

            case premature(Swift.String)

            case unreleasable(Swift.String)

            case unended(Swift.String)

            case unresolved(Swift.String)

            case unbuilt(Swift.String)

            case untested(Swift.String)

            case unproven([Release.Server.Test], Swift.String)

            case unpackaged(Swift.String)

            case unchecked(Swift.String)

            case unsaved(Swift.String)

            case unrestored(Swift.String)

            case unexpected(Swift.String)

            case outdated(Swift.String)

            case unpushed(Swift.String)

            case refused(Swift.String)

            case unstarted(commit: Git.Object.ID?, said: Swift.String)

            case undeployed(deployment: Deployment.ID, state: Swift.String, image: OCI.Distribution.Reference, previous: OCI.Distribution.Reference?)

            case unanswered(Swift.String)

            case unkept

            case replaced(Swift.String)

            case unfrozen(Swift.String)

            case unthawed(Swift.String)

            case unmoved(Swift.String)

            case unrenamed(Swift.String)

            case uncompared(Swift.String)

            case different(Swift.String)
        }
    }

    extension Release.Server.Failure {
        public var reason: Swift.String {
            switch self {
            case .unfetched(let said): "the clone could not be made exactly main:\n\(said)"
            case .stopped(let said): "stopped before the push: \(said)"
            case .premature(let said): "a release this one depends on is not live yet; nothing was built:\n\(said)"
            case .unreleasable(let said): "the named commit is not released; nothing was built:\n\(said)"
            case .unended(let said): "an older release does not end; nothing was built:\n\(said)"
            case .unresolved(let said): "the dependencies were not resolved:\n\(said)"
            case .unbuilt(let said): "the Linux build failed; nothing was pushed:\n\(said)"
            case .untested(let said): "the server's tests failed; no pins were recorded:\n\(said)"
            case .unproven(let tests, let said): "a required test did not pass, so nothing was pushed: \(tests.map(\.filter).joined(separator: ", "))\n\(said)"
            case .unpackaged(let said): "the image was not made; nothing was pushed:\n\(said)"
            case .unchecked(let said): "the image failed its check; nothing was pushed:\n\(said)"
            case .unsaved(let said): "the backup of the database was not made; nothing was deployed:\n\(said)"
            case .unrestored(let said): "the restore of the backup is not proved; nothing was deployed:\n\(said)"
            case .unexpected(let said): "the migrations are not exactly those the order names; nothing was deployed:\n\(said)"
            case .outdated(let said): "the backup is older than 90 minutes; nothing was deployed:\n\(said)"
            case .unpushed(let said): "the registry refused the image; nothing was deployed:\n\(said)"
            case .refused(let said): "the host refused the image; what ran before still runs:\n\(said)"

            case .unstarted(let commit, let said):
                "the host took commit \(commit.map { "\($0)" } ?? "(none)") twice but started no deployment of it; what ran before still runs. It said:\n\(said)"

            case .undeployed(let deployment, let state, let image, let previous):
                "the host stopped deployment \(deployment) of \(image) in state \(state); what ran before: \(previous.map { "\($0)" } ?? "nothing")"

            case .unanswered(let said): "the deployed server does not answer as its release expects:\n\(said)"

            case .unkept: "no healthy image other than the running one is kept on this machine"

            case .replaced(let by): "replaced by \(by)"
            case .unfrozen(let said): "the schema was not frozen:\n\(said)"
            case .unthawed(let said): "the schema was not thawed:\n\(said)"
            case .unrenamed(let said): "the schema kept its name:\n\(said)"
            case .unmoved(let said): "the schema was not moved; its source is as it was:\n\(said)"
            case .uncompared(let said): "the schemas were not compared:\n\(said)"
            case .different(let said): "source and target are not proved the same:\n\(said)"
            }
        }

        public var step: Swift.String {
            let line = reason.prefix { $0 != "\n" }
            return Swift.String(line.hasSuffix(":") ? line.dropLast() : line)
        }
    }
#endif
