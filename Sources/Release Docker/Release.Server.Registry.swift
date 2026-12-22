#if Docker
    package import Release_Server

    extension Release.Server.Registry {
        package static func docker(_ server: Release.Server, package: Path::Path, program: Process.Program) -> Self {
            Self(
                kept: { input in
                    let listed = program.run([
                        "docker", "images", "--filter", "label=\(Release.Server.Docker.label)=\(input.tree)", "--format", "{{.Repository}}:{{.Tag}}", "\(server.image)",
                    ])
                    return listed.output.split(separator: "\n").lazy
                        .map { Swift.String($0.trimming(where: \.isWhitespace)) }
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
                    let named = OCI.Distribution.Reference(rawValue: Swift.String(inspected.output.trimming(where: \.isWhitespace)))
                    guard let named, named.digest != nil else { throw .init("Docker names no digest for \(input.tag) after its push:\n\(inspected.said)") }
                    return named
                },
                prune: { input in
                    let images = program.run(["docker", "images", "\(server.image)", "--format", "{{.Repository}}:{{.Tag}}"]).output.split(separator: "\n")
                        .filter { !$0.hasSuffix(":\(Release.Server.Docker.previous)") && !$0.hasSuffix(":\(Release.Server.Docker.current)") }
                    for (index, old) in images.enumerated() where Cardinal(Swift.UInt(index)) >= input.count { _ = program.run(["docker", "rmi", Swift.String(old)]) }
                },
                settle: { input throws(Release.Server.Cause) in
                    let marks = [(input.previous, Release.Server.Docker.previous), (input.image, Release.Server.Docker.current)]
                    for (image, mark) in marks {
                        guard let image else { continue }
                        let tagged = program.run(["docker", "tag", "\(image)", Release.Server.Docker.named(mark, of: server.image)])
                        guard tagged.succeeded else { throw tagged.cause }
                    }
                },
                healthy: { _ in
                    [Release.Server.Docker.current, Release.Server.Docker.previous].compactMap { mark in
                        let name = Release.Server.Docker.named(mark, of: server.image)
                        let listed = program.run(["docker", "inspect", "--format", "{{range .RepoDigests}}{{println .}}{{end}}", name])
                        guard listed.succeeded else { return nil }
                        return listed.output.split(separator: "\n").lazy
                            .map { Swift.String($0.trimming(where: \.isWhitespace)) }
                            .compactMap(OCI.Distribution.Reference.init(rawValue:))
                            .first { $0.digest != nil }
                    }
                }
            )
        }
    }
#endif
