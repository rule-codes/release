#if Clever
    import IETF_RFC_8259
    public import Release_Server

    extension Release.Server.Host {
        public struct Clever: Sendable, Equatable {
            public let id: Swift.String

            public let name: Swift.String

            public init(id: Swift.String, name: Swift.String) {
                self.id = id
                self.name = name
            }
        }
    }

    extension Release.Server.Host.Clever {
        public func dockerfile(_ image: Swift.String) -> Swift.String {
            "# What Clever Cloud runs: \(name), built and pushed by its release.\nFROM \(image)\n"
        }

        public static func image(in dockerfile: Swift.String) -> Swift.String? {
            dockerfile.split(separator: "\n").first { $0.hasPrefix("FROM ") }.map { Swift.String($0.dropFirst(5)) }
        }

        public static func deployments(in activity: Swift.String) -> [Release.Server.Deployment]? {
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(activity.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return nil
            }
            guard let entries = value.array else { return nil }
            return entries.compactMap { entry in
                guard let id = entry["uuid"]?.string, let commit = entry["commit"]?.string, let state = entry["state"]?.string else { return nil }
                let parsed: Release.Server.Deployment.State =
                    switch state {
                    case "OK": .running
                    case "WIP": .working
                    default: .failed(state)
                    }
                return .init(id: id, commit: commit, state: parsed)
            }
        }
    }

    extension Release.Server.Host {
        package static func clever(
            _ application: Clever,
            // swift-linter:disable:next raw concept
            // REASON: a folder on this machine that the release owns, handed to git and the Clever CLI as written.
            folder: Swift.String,
            program: Release.Server.Program,
            write: @escaping @Sendable (_ text: Swift.String, _ path: Swift.String) throws(Release.Server.Cause) -> Void,
            read: @escaping @Sendable (_ path: Swift.String) -> Swift.String?
        ) -> Self {
            Self(
                running: { _ in
                    read(folder + "/Dockerfile").flatMap(Clever.image(in:))
                },
                deploy: { input throws(Release.Server.Cause) in
                    try write(application.dockerfile(input.image), folder + "/Dockerfile")
                    let git = ["git", "-C", folder]
                    if !program.run(git + ["rev-parse", "--git-dir"]).succeeded {
                        let made = program.run(["git", "init", "--quiet", "--initial-branch", "main", folder])
                        guard made.succeeded else { throw made.cause }
                    }
                    if read(folder + "/.clever.json") == nil {
                        let linked = program.run(["clever", "link", application.id, "--alias", application.name], in: folder)
                        guard linked.succeeded else { throw linked.cause }
                    }
                    _ = program.run(git + ["config", "http.postBuffer", "157286400"])
                    let added = program.run(git + ["add", "Dockerfile"])
                    guard added.succeeded else { throw added.cause }
                    if !program.run(git + ["diff", "--cached", "--quiet"]).succeeded {
                        let committed = program.run(git + ["commit", "--quiet", "--message", "Deploy \(input.image)"])
                        guard committed.succeeded else { throw committed.cause }
                    }
                    let commit = Release.Server.Check.trimmed(program.run(git + ["rev-parse", "HEAD"]).output)
                    guard !commit.isEmpty else { throw .init("the deploy repository \(folder) has no commit") }
                    let deployed = program.run(
                        ["clever", "deploy", "--force", "--quiet", "--exit-on", "deploy-start", "--same-commit-policy", "rebuild"],
                        in: folder
                    )
                    return .init(commit: commit, said: deployed.said + (deployed.succeeded ? "" : "\nexit status \(deployed.status)"))
                },
                deployments: { _ throws(Release.Server.Cause) in
                    let listed = program.run(["clever", "activity", "--app", application.id, "--format", "json"])
                    guard listed.succeeded else { throw listed.cause }
                    guard let deployments = Clever.deployments(in: listed.output) else {
                        throw .init("clever activity answered no list of deployments:\n\(listed.said)")
                    }
                    return deployments
                }
            )
        }
    }
#endif
