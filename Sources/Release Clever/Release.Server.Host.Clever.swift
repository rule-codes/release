#if Clever
    import IETF_RFC_8259
    import Kernel_File
    public import Release_Server

    extension Release.Server.Host {
        public struct Clever: Sendable, Equatable {
            public let id: ID

            public let name: Alias

            public init(id: ID, name: Alias) {
                self.id = id
                self.name = name
            }
        }
    }

    extension Release.Server.Host.Clever {
        public typealias ID = Tagged<Release.Server.Host.Clever, Swift.String>

        public typealias Alias = Tagged<Release.Server.Host.Clever.ID, Swift.String>

        public func dockerfile(_ image: OCI.Distribution.Reference) -> Swift.String {
            "# What Clever Cloud runs: \(name.underlying), built and pushed by its release.\nFROM \(image)\n"
        }

        public static func image(in dockerfile: Swift.String) -> OCI.Distribution.Reference? {
            dockerfile.split(separator: "\n").first { $0.hasPrefix("FROM ") }.flatMap { OCI.Distribution.Reference(rawValue: Swift.String($0.dropFirst(5))) }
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
                guard
                    let id = entry["uuid"]?.string,
                    let commit = entry["commit"]?.string.flatMap(Git.Object.ID.init(rawValue:)),
                    let state = entry["state"]?.string
                else { return nil }
                let parsed: Release.Server.Deployment.State =
                    switch state {
                    case "OK": .running
                    case "WIP": .working
                    default: .failed(state)
                    }
                return .init(id: .init(_unchecked: id), commit: commit, state: parsed)
            }
        }
    }

    extension Release.Server.Host {
        package static func clever(
            _ application: Clever,
            folder: Path::Path,
            program: Release.Program,
            write: @escaping @Sendable (_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) -> Void,
            read: @escaping @Sendable (_ path: Path::Path) -> Swift.String?
        ) -> Self {
            let dockerfile: Path::Path = folder / ("Dockerfile" as Path::Path)
            let link: Path::Path = folder / (".clever.json" as Path::Path)
            return Self(
                ready: { _ throws(Release.Server.Cause) in
                    let profile = program.run(["clever", "profile"])
                    guard profile.succeeded else { throw .init("the Clever CLI is not logged in; run clever login:\n\(profile.said)") }
                },
                running: { _ in
                    read(dockerfile).flatMap(Clever.image(in:))
                },
                deploy: { input throws(Release.Server.Cause) in
                    try write(application.dockerfile(input.image), dockerfile)
                    let git = ["git", "-C", folder.string]
                    if !program.run(git + ["rev-parse", "--git-dir"]).succeeded {
                        let made = program.run(["git", "init", "--quiet", "--initial-branch", "main", folder.string])
                        guard made.succeeded else { throw made.cause }
                    }
                    if read(link) == nil {
                        let linked = program.run(["clever", "link", application.id.underlying, "--alias", application.name.underlying], in: folder)
                        guard linked.succeeded else { throw linked.cause }
                    }
                    _ = program.run(git + ["config", "http.postBuffer", "157286400"])
                    let added = program.run(git + ["add", "Dockerfile"])
                    guard added.succeeded else { throw added.cause }
                    if !program.run(git + ["diff", "--cached", "--quiet"]).succeeded {
                        let committed = program.run(git + ["commit", "--quiet", "--message", "Deploy \(input.image)"])
                        guard committed.succeeded else { throw committed.cause }
                    }
                    let head = Release.trimmed(program.run(git + ["rev-parse", "HEAD"]).output)
                    guard let commit = Git.Object.ID(rawValue: head) else { throw .init("the deploy repository \(folder) has no commit") }
                    let deployed = program.run(
                        ["clever", "deploy", "--force", "--quiet", "--exit-on", "deploy-start", "--same-commit-policy", "rebuild"],
                        in: folder
                    )
                    return .init(commit: commit, said: deployed.said + (deployed.succeeded ? "" : "\n\(deployed.exit)"))
                },
                deployments: { _ throws(Release.Server.Cause) in
                    let listed = program.run(["clever", "activity", "--app", application.id.underlying, "--format", "json"])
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
