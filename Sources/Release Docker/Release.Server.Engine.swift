#if Docker
    package import Release_Server
    #if os(Linux)
        import Linux_Kernel_Thread
    #endif

    extension Release.Server.Engine {
        package static func docker(_ program: Release.Program) -> Self {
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
                },
                address: { input in
                    let published = program.run(["docker", "port", "\(input.container)", "\(input.port.value)/tcp"])
                    guard published.succeeded else { return nil }
                    guard let line = published.output.split(separator: "\n").first else { return nil }
                    do {
                        return try IETF.RFC.`3986`.URI.Authority(Release.trimmed(Swift.String(line)))
                    } catch {
                        return nil
                    }
                },
                state: { input in
                    let running = Release.trimmed(program.run(["docker", "inspect", "--format", "{{.State.Running}}", "\(input.container)"]).output)
                    return running == "true" ? .running : .stopped
                },
                stack: { input in
                    #if os(Linux)
                        let pid = Release.trimmed(program.run(["docker", "inspect", "--format", "{{.State.Pid}}", "\(input.container)"]).output)
                        guard let process = Int32(pid), process > 0 else { return nil }
                        do {
                            return try Linux.Thread.Stack.Use(of: .init(process)).peak
                        } catch {
                            return nil
                        }
                    #else
                        return nil
                    #endif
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
