#if Docker
    package import Release_Server

    extension Release.Server.Registry {
        // swift-linter:disable:next raw concept
        // REASON: the package's folder in the clone on this machine, where its Dockerfile and build context are.
        package static func docker(_ server: Release.Server, package: Swift.String, program: Release.Server.Program) -> Self {
            Self(
                kept: { input in
                    let listed = program.run(["docker", "images", "--filter", "label=\(Release.Server.label)=\(input.tree)", "--format", "{{.Repository}}:{{.Tag}}", server.image])
                    return listed.output.split(separator: "\n").lazy
                        .map { Release.Server.Check.trimmed(Swift.String($0)) }
                        .first { !$0.isEmpty && !$0.contains("<none>") }
                },
                build: { input throws(Release.Server.Cause) in
                    let built = program.run(
                        [
                            "docker", "build", "--quiet", "--platform", server.platform, "--build-context", "binary=.build/image",
                            "--label", "\(Release.Server.label)=\(input.tree)", "-t", input.tag, ".",
                        ],
                        in: package
                    )
                    guard built.succeeded else { throw built.cause }
                },
                push: { input throws(Release.Server.Cause) in
                    let pushed = program.run(["docker", "push", "--quiet", input.tag])
                    guard pushed.succeeded else { throw pushed.cause }
                    let inspected = program.run(["docker", "inspect", "--format", "{{index .RepoDigests 0}}", input.tag])
                    let digest = Release.Server.Check.trimmed(inspected.output)
                    guard digest.contains("@sha256:") else { throw .init("Docker names no digest for \(input.tag) after its push:\n\(inspected.said)") }
                    return digest
                },
                prune: { input in
                    let images = program.run(["docker", "images", server.image, "--format", "{{.Repository}}:{{.Tag}}"]).output.split(separator: "\n")
                    for old in images.dropFirst(input.count) { _ = program.run(["docker", "rmi", Swift.String(old)]) }
                }
            )
        }
    }

    extension Release.Server.Engine {
        package static func docker(_ program: Release.Server.Program) -> Self {
            Self(
                network: { input throws(Release.Server.Cause) in
                    let made = program.run(["docker", "network", "create", input.name])
                    guard made.succeeded else { throw made.cause }
                },
                start: { input throws(Release.Server.Cause) in
                    let container = input.container
                    var arguments = ["docker", "run", "--detach", "--name", container.name, "--network", container.network]
                    if let platform = container.platform { arguments += ["--platform", platform] }
                    if let port = container.port { arguments += ["--publish", "127.0.0.1::\(port.value)"] }
                    for (name, value) in container.environment.sorted(by: { $0.key < $1.key }) { arguments += ["--env", "\(name)=\(value)"] }
                    let started = program.run(arguments + [container.image])
                    guard started.succeeded else { throw started.cause }
                },
                execute: { input throws(Release.Server.Cause) in
                    let done = program.run(["docker", "exec", input.container] + input.arguments)
                    guard done.succeeded else { throw done.cause }
                },
                address: { input in
                    let published = program.run(["docker", "port", input.container, "\(input.port.value)/tcp"])
                    guard published.succeeded else { return nil }
                    return published.output.split(separator: "\n").first.map { Release.Server.Check.trimmed(Swift.String($0)) }.flatMap { $0.isEmpty ? nil : $0 }
                },
                running: { input in
                    Release.Server.Check.trimmed(program.run(["docker", "inspect", "--format", "{{.State.Running}}", input.container]).output) == "true"
                },
                log: { input in
                    program.run(["docker", "logs", "--tail", "\(input.lines)", input.container]).said
                },
                remove: { input in
                    _ = program.run(["docker", "rm", "--force", "--volumes"] + input.containers)
                    _ = program.run(["docker", "network", "rm", input.network])
                }
            )
        }
    }
#endif
