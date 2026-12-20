#if Docker
    package import Release_Server
    #if os(Linux)
        import Linux_Kernel_Thread
    #endif

    extension Release.Server.Registry {
        package static func docker(_ server: Release.Server, package: Path::Path, program: Release.Program) -> Self {
            Self(
                ready: { _ throws(Release.Server.Cause) in
                    let info = program.run(["docker", "info", "--format", "{{.ServerVersion}}"])
                    guard info.succeeded else { throw .init("Docker does not run:\n\(info.said)") }
                    let said = program.run(["docker", "manifest", "inspect", "\(server.image)"]).said.lowercased()
                    for refusal in ["unauthorized", "denied", "authentication required"] where said.contains(refusal) {
                        throw .init("the registry refuses this machine for \(server.image); run docker login:\n\(said)")
                    }
                },
                kept: { input in
                    let listed = program.run([
                        "docker", "images", "--filter", "label=\(Release.Server.Docker.label)=\(input.tree)", "--format", "{{.Repository}}:{{.Tag}}", "\(server.image)",
                    ])
                    return listed.output.split(separator: "\n").lazy
                        .map { Release.trimmed(Swift.String($0)) }
                        .compactMap(OCI.Distribution.Reference.init(rawValue:))
                        .first
                },
                build: { input throws(Release.Server.Cause) in
                    let built = program.run(
                        [
                            "docker", "build", "--quiet", "--platform", "\(server.platform)", "--build-context", "binary=.build/image",
                            "--label", "\(Release.Server.Docker.label)=\(input.tree)", "-t", "\(input.tag)", ".",
                        ],
                        in: package
                    )
                    guard built.succeeded else { throw built.cause }
                },
                push: { input throws(Release.Server.Cause) in
                    let pushed = program.run(["docker", "push", "--quiet", "\(input.tag)"])
                    guard pushed.succeeded else { throw pushed.cause }
                    let inspected = program.run(["docker", "inspect", "--format", "{{index .RepoDigests 0}}", "\(input.tag)"])
                    let named = OCI.Distribution.Reference(rawValue: Release.trimmed(inspected.output))
                    guard let named, named.digest != nil else { throw .init("Docker names no digest for \(input.tag) after its push:\n\(inspected.said)") }
                    return named
                },
                prune: { input in
                    let images = program.run(["docker", "images", "\(server.image)", "--format", "{{.Repository}}:{{.Tag}}"]).output.split(separator: "\n")
                        .filter { !$0.hasSuffix(":\(Release.Server.Docker.previous)") && !$0.hasSuffix(":\(Release.Server.Docker.current)") }
                    for (index, old) in images.enumerated() where Cardinal(Swift.UInt(index)) >= input.count { _ = program.run(["docker", "rmi", Swift.String(old)]) }
                },
                settle: { input throws(Release.Server.Cause) in
                    let previous = Release.Server.Docker.named(Release.Server.Docker.previous, of: server.image)
                    let current = Release.Server.Docker.named(Release.Server.Docker.current, of: server.image)
                    func digest(_ name: Swift.String) -> Swift.String {
                        Release.trimmed(program.run(["docker", "inspect", "--format", "{{.Id}}", name]).output)
                    }
                    if let running = input.previous {
                        let known = digest(current)
                        let present = program.run(["docker", "image", "inspect", "\(running)"])
                        if !known.isEmpty, present.succeeded, digest("\(running)") == known {
                            let tagged = program.run(["docker", "tag", "\(running)", previous])
                            guard tagged.succeeded else { throw tagged.cause }
                        }
                    }
                    let tagged = program.run(["docker", "tag", "\(input.image)", current])
                    guard tagged.succeeded else { throw tagged.cause }
                },
                retained: { _ in
                    let name = Release.Server.Docker.named(Release.Server.Docker.previous, of: server.image)
                    let listed = program.run(["docker", "inspect", "--format", "{{range .RepoDigests}}{{println .}}{{end}}", name])
                    guard listed.succeeded else { return nil }
                    return listed.output.split(separator: "\n").lazy
                        .map { Release.trimmed(Swift.String($0)) }
                        .compactMap(OCI.Distribution.Reference.init(rawValue:))
                        .first { $0.digest != nil }
                },
            )
        }
    }
#endif
