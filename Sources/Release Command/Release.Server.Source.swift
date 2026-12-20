#if Command
    import Git
    import Kernel_File
    import Path

    extension Release.Server.Source {
        static func git(_ server: Release.Server, clone root: Path::Path, client: Git.Client = Git.Client()) -> Self {
            let resolved: Path::Path = server.folder.map { $0 / ("Package.resolved" as Path::Path) } ?? "Package.resolved"
            let tracked: Git.Path = "\(resolved.string)"
            let remote = "\(server.repository)"
            return Self(
                prepare: { _ throws(Release.Server.Cause) in
                    let main = try Self.main()
                    do throws(Git.Client.Error) {
                        var cloned = false
                        do { cloned = try client.repository(at: root) } catch {}
                        if !cloned {
                            try client.clone(remote, to: root)
                        }
                        try client.fetch("origin", ref: main.branch, into: main.tracking, at: root)
                        let discarded = try client.status(at: root).compactMap { Path::Path(checking: Swift.String(decoding: $0.path, as: UTF8.self)) }
                        try client.discard(at: root)
                        let head = try client.head(main.tracking, at: root)
                        try client.checkout(detached: head, at: root)
                        return .init(head: head, discarded: discarded)
                    } catch {
                        throw Self.cause(error)
                    }
                },
                commit: { input throws(Release.Server.Cause) in
                    do throws(Git.Client.Error) {
                        try client.add(forcing: [tracked], at: root)
                        if try client.staged(at: root).contains(resolved.string) {
                            _ = try client.commit(message: input.message, at: root)
                        }
                        let head = try client.head(at: root)
                        let tree = try client.tree(of: head, at: root)
                        return .init(id: head, tree: tree)
                    } catch {
                        throw Self.cause(error)
                    }
                },
                newest: { _ throws(Release.Server.Cause) in
                    let main = try Self.main()
                    do throws(Git.Client.Error) {
                        return try client.probe(remote, ref: main.branch).object
                    } catch {
                        throw Self.cause(error)
                    }
                },
                head: { input throws(Release.Server.Cause) in
                    let main = try Self.main()
                    do throws(Git.Client.Error) {
                        return try client.probe("\(input.repository)", ref: main.branch).object
                    } catch {
                        throw Self.cause(error)
                    }
                },
                follows: { input in
                    if input.later == input.earlier { return true }
                    do { return try client.ancestor(input.earlier, of: input.later, at: root) } catch { return false }
                },
                resolved: { input in
                    do {
                        return try client.contents(of: tracked, at: input.commit, in: root).map { Swift.String(decoding: $0, as: UTF8.self) }
                    } catch {
                        return nil
                    }
                },
                record: { input in
                    let main: (branch: Git.Ref.Name, tracking: Git.Ref.Name)
                    do throws(Release.Server.Cause) {
                        main = try Self.main()
                    } catch {
                        return .refused(error)
                    }
                    do throws(Git.Client.Error) {
                        let now = try client.probe(remote, ref: main.branch).object
                        if now == input.commit { return .recorded }
                        guard now == input.expected else { return .moved(now) }
                        try client.push(input.commit, to: "origin", as: main.branch, at: root)
                        return .recorded
                    } catch {
                        return .refused(Self.cause(error))
                    }
                }
            )
        }

        static func main() throws(Release.Server.Cause) -> (branch: Git.Ref.Name, tracking: Git.Ref.Name) {
            do throws(Git.Ref.Name.Error) {
                return (try .branch("main"), try .remote("origin", branch: "main"))
            } catch {
                throw .init("the ref names of main: \(error)")
            }
        }

        static func cause(_ error: Git.Client.Error) -> Release.Server.Cause { .init("\(error)") }
    }
#endif
