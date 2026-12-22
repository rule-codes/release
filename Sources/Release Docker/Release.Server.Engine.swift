#if Docker
    package import Release_Server

    extension Release.Server.Engine {
        package static func docker(_ program: Process.Program) -> Self {
            Self(
                network: { input throws(Release.Server.Cause) in
                    let made = program.run(["docker", "network", "create", "\(input.name)"])
                    guard made.succeeded else { throw made.cause }
                },
                start: { input throws(Release.Server.Cause) in
                    let container = input.container
                    var arguments = ["docker", "run", "--detach", "--name", "\(container.name)", "--network", "\(container.network)"]
                    if let platform = container.platform { arguments += ["--platform", "\(platform)"] }
                    if let port = container.port { arguments += ["--publish", "127.0.0.1::\(port.value)"] }
                    for (name, value) in container.environment.sorted(by: { $0.key < $1.key }) { arguments += ["--env", "\(name)=\(value)"] }
                    let started = program.run(arguments + ["\(container.image)"])
                    guard started.succeeded else { throw started.cause }
                },
                execute: { input throws(Release.Server.Cause) in
                    let done = program.run(["docker", "exec", "\(input.container)"] + input.arguments)
                    guard done.succeeded else { throw done.cause }
                    return done.output
                },
                run: { input throws(Release.Server.Cause) in
                    let ran = program.run(
                        ["docker", "run", "--rm", "--network", "none", "--platform", "\(input.platform)", "--entrypoint", input.program.underlying, "\(input.image)"]
                            + input.arguments
                    )
                    guard ran.succeeded else { throw ran.cause }
                    return ran.output
                },
                address: { input in
                    let published = program.run(["docker", "port", "\(input.container)", "\(input.port.value)/tcp"])
                    guard published.succeeded else { return nil }
                    guard let line = published.output.split(separator: "\n").first else { return nil }
                    do {
                        return try IETF.RFC.`3986`.URI.Authority(Swift.String(line.trimming(where: \.isWhitespace)))
                    } catch {
                        return nil
                    }
                },
                state: { input in
                    let running = Swift.String(program.run(["docker", "inspect", "--format", "{{.State.Running}}", "\(input.container)"]).output.trimming(where: \.isWhitespace))
                    return running == "true" ? .running : .stopped
                },
                log: { input in
                    program.run(["docker", "logs", "--tail", "\(input.lines)", "\(input.container)"]).said
                },
                remove: { input in
                    _ = program.run(["docker", "rm", "--force", "--volumes"] + input.containers.map(\.description))
                    _ = program.run(["docker", "network", "rm", "\(input.network)"])
                }
            )
        }
    }
#endif
