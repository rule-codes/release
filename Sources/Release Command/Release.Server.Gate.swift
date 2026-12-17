#if Command
    import Path
    extension Release.Server.Gate {
        // swift-linter:disable:next raw concept
        // REASON: the clone's folder on this machine, handed to git as written.
        static func github(_ server: Release.Server, clone: Swift.String, program: Release.Server.Program) -> Self {
            let repository = Release.Server.Census.repository(of: server.repository) ?? ""
            return Self(
                publish: { input throws(Release.Server.Cause) in
                    let pushed = program.run(["git", "push", "--quiet", "--force", "origin", "\(input.commit):refs/heads/\(input.branch)"], in: clone)
                    guard pushed.succeeded else { throw pushed.cause }
                },
                run: { input in
                    let name = input.workflow.file.description.split(separator: "/").last.map(Swift.String.init) ?? ""
                    let listed = program.run(
                        ["gh", "run", "list", "--repo", repository, "--workflow", name, "--commit", input.commit, "--limit", "1", "--json", "status,conclusion,url"],
                        in: clone
                    )
                    return listed.succeeded ? .listed(listed.output) : .waiting
                },
                remove: { input in
                    _ = program.run(["git", "push", "--quiet", "origin", "--delete", input.branch], in: clone)
                }
            )
        }
    }
#endif
