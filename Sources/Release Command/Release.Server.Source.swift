#if Command
    import Git
    import Path

    extension Release.Server.Source {
        // swift-linter:disable:next raw concept
        // REASON: the clone's folder and the package's folder in it on this machine, validated as paths on each call.
        static func git(_ server: Release.Server, clone: Swift.String, client: Git.Client = Git.Client()) -> Self {
            let resolved = server.folder.isEmpty ? "Package.resolved" : server.folder + "/Package.resolved"
            let main = "refs/remotes/origin/main"
            return Self(
                prepare: { _ throws(Release.Server.Cause) in
                    let root = try Self.path(clone)
                    do throws(Git.Client.Error) {
                        if !((try? client.repository(at: root)) ?? false) {
                            try client.clone(server.repository, to: root)
                        }
                        try client.fetch("origin", ref: try Self.ref("main"), into: try Self.ref(main), at: root)
                        let discarded = try client.status(at: root).map { Swift.String(decoding: $0.path, as: UTF8.self) }
                        try client.discard(at: root)
                        let head = try client.head(main, at: root)
                        try client.checkout(detached: head, at: root)
                        return .init(head: head.description, discarded: discarded)
                    } catch {
                        throw Self.cause(error)
                    }
                },
                commit: { input throws(Release.Server.Cause) in
                    let root = try Self.path(clone)
                    do throws(Git.Client.Error) {
                        try client.add(forcing: [resolved], at: root)
                        if try client.staged(at: root).contains(resolved) {
                            _ = try client.commit(message: input.message, at: root)
                        }
                        let head = try client.head(at: root)
                        let tree = try client.tree(of: head, at: root)
                        return .init(id: head.description, short: Swift.String(head.description.prefix(7)), tree: tree.description)
                    } catch {
                        throw Self.cause(error)
                    }
                },
                newest: { _ throws(Release.Server.Cause) in
                    do throws(Git.Client.Error) {
                        return try client.probe(server.repository, ref: try Self.ref("refs/heads/main")).object.description
                    } catch {
                        throw Self.cause(error)
                    }
                },
                follows: { input in
                    guard let root = try? path(clone), let later = Git.Object.ID(rawValue: input.later), let earlier = Git.Object.ID(rawValue: input.earlier) else { return false }
                    return later == earlier || ((try? client.ancestor(earlier, of: later, at: root)) ?? false)
                },
                resolved: { input in
                    guard let root = try? path(clone), let commit = Git.Object.ID(rawValue: input.commit) else { return nil }
                    return ((try? client.contents(of: resolved, at: commit, in: root)) ?? nil).map { Swift.String(decoding: $0, as: UTF8.self) }
                },
                record: { input in
                    let root: Path::Path
                    do throws(Release.Server.Cause) { root = try Self.path(clone) } catch { return .refused(error) }
                    do throws(Git.Client.Error) {
                        let main = try Self.ref("refs/heads/main")
                        let now = try client.probe(server.repository, ref: main).object.description
                        if now == input.commit { return .recorded }
                        guard now == input.expected else { return .moved(now) }
                        guard let commit = Git.Object.ID(rawValue: input.commit) else { return .refused(.init("no commit \(input.commit)")) }
                        try client.push(commit, to: "origin", as: main, at: root)
                        return .recorded
                    } catch {
                        return .refused(Self.cause(error))
                    }
                }
            )
        }

        static func path(_ text: Swift.String) throws(Release.Server.Cause) -> Path::Path {
            do throws(Path::Path.Error) { return try Path::Path(validating: text) } catch { throw .init("\(text): \(error)") }
        }

        static func ref(_ text: Swift.String) throws(Git.Client.Error) -> Git.Ref.Name {
            guard let name = Git.Ref.Name(rawValue: text) else { throw .object(text) }
            return name
        }

        static func cause(_ error: Git.Client.Error) -> Release.Server.Cause { .init("\(error)") }
    }
#endif
