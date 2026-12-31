#if Command
    import File_System
    import File_System_Interface
    import Git
    import Git_Client
    import Kernel_File
    import Path

    extension Release.Server.Source {
        static func git(_ server: Release.Server, clone root: Path::Path, migrating: Git.Path? = nil, client: Git.Client = Git.Client()) -> Self {
            let resolved: Path::Path = server.folder.map { $0 / ("Package.resolved" as Path::Path) } ?? "Package.resolved"
            let tracked: Git.Path = "\(resolved.string)"
            let manifest: Path::Path = server.folder.map { $0 / ("Package.swift" as Path::Path) } ?? "Package.swift"
            let declared: Git.Path = "\(manifest.string)"
            let remote = "\(server.repository)"
            return Self(
                prepare: { _ throws(Release.Server.Cause) in
                    let main = try Self.main()
                    return try Self.told { () throws(Git.Client.Error) in try Self.exact(remote, main, at: root, client) }
                },
                commit: { input throws(Release.Server.Cause) in
                    try Self.told { () throws(Git.Client.Error) in
                        try client.add(forcing: [tracked], at: root)
                        if try client.staged(at: root).contains(resolved.string) {
                            _ = try client.commit(message: input.message, at: root)
                        }
                        return Release.Server.Commit(id: try client.head(at: root))
                    }
                },
                join: { input throws(Release.Server.Cause) in
                    try Self.told { () throws(Git.Client.Error) in
                        try client.discard(at: root)
                        try client.checkout(detached: input.head, at: root)
                        try client.merge("\(input.commit)", mode: .ours, at: root)
                    }
                },
                contains: { input in
                    do {
                        return try client.ancestor(input.commit, of: input.descendant, at: root)
                    } catch {
                        return false
                    }
                },
                checkout: { input throws(Release.Server.Cause) in
                    try Self.told { () throws(Git.Client.Error) in
                        try client.discard(at: root)
                        try client.checkout(detached: input.commit, at: root)
                    }
                },
                place: { input throws(Release.Server.Cause) in
                    let bytes = try Self.told { () throws(Git.Client.Error) in try client.contents(of: tracked, at: input.commit, in: root) }
                    guard let bytes else { throw .init("\(input.commit) holds no \(tracked)") }
                    try Release.Server.Command.write(Swift.String(decoding: bytes, as: UTF8.self), root / resolved)
                },
                head: { input throws(Release.Server.Cause) in
                    let main = try Self.main()
                    return try Self.told { () throws(Git.Client.Error) in try client.probe("\(input.repository)", ref: main.branch).object }
                },
                resolved: { input in
                    do {
                        return try client.contents(of: tracked, at: input.commit, in: root).map { Swift.String(decoding: $0, as: UTF8.self) }
                    } catch {
                        return nil
                    }
                },
                manifest: { input in
                    do {
                        return try client.contents(of: declared, at: input.commit, in: root).map { Swift.String(decoding: $0, as: UTF8.self) }
                    } catch {
                        return nil
                    }
                },
                migrating: { input throws(Release.Server.Cause) in
                    guard let migrating else { return nil }
                    let bytes = try Self.told { () throws(Git.Client.Error) in try client.contents(of: migrating, at: input.commit, in: root) }
                    return bytes.map { .init(path: migrating, text: Swift.String(decoding: $0, as: UTF8.self)) }
                },
                record: { input in
                    do throws(Release.Server.Cause) {
                        let main = try Self.main()
                        func held() throws(Release.Server.Cause) -> Git.Object.ID {
                            try Self.told { () throws(Git.Client.Error) in try client.probe(remote, ref: main.branch).object }
                        }
                        let now = try held()
                        if now == input.commit { return .recorded }
                        guard now == input.expected else { return .moved(now) }
                        do throws(Release.Server.Cause) {
                            try Self.told { () throws(Git.Client.Error) in try client.push(input.commit, to: "origin", as: main.branch, at: root) }
                        } catch {
                            let newer = try held()
                            guard newer == input.expected else { return .moved(newer) }
                            throw error
                        }
                        return .recorded
                    } catch {
                        return .refused(error)
                    }
                }
            )
        }

        static func exact(
            _ remote: Swift.String,
            _ refs: (branch: Git.Ref.Name, tracking: Git.Ref.Name),
            at root: Path::Path,
            _ client: Git.Client,
            writing: File.System.Writing = .system
        ) throws(Git.Client.Error) -> Release.Server.Checkout {
            var cloned = false
            do { cloned = try client.repository(at: root) } catch {}
            var replaced: Swift.String?
            if cloned {
                var origin = ""
                do { origin = try client.remote("origin", at: root) } catch {}
                if origin != remote {
                    do { try writing.delete(at: root, contents: .deleted) } catch {}
                    replaced = origin.isEmpty ? "no repository" : origin
                    cloned = false
                }
            }
            if !cloned {
                try client.clone(remote, to: root)
            }
            try client.fetch("origin", ref: refs.branch, into: refs.tracking, at: root)
            let discarded = try client.status(at: root).compactMap { Path::Path(checking: Swift.String(decoding: $0.path, as: UTF8.self)) }
            try client.discard(at: root)
            let head = try client.head(refs.tracking, at: root)
            try client.checkout(detached: head, at: root)
            return .init(head: head, discarded: discarded, replaced: replaced)
        }

        static func main() throws(Release.Server.Cause) -> (branch: Git.Ref.Name, tracking: Git.Ref.Name) { try refs("main") }

        static func refs(_ branch: Git.Branch) throws(Release.Server.Cause) -> (branch: Git.Ref.Name, tracking: Git.Ref.Name) {
            do throws(Git.Ref.Name.Error) {
                return (try .branch(branch), try .remote("origin", branch: branch))
            } catch {
                throw .init("the ref names of \(branch): \(error)")
            }
        }

        static func told<Value>(_ make: () throws(Git.Client.Error) -> Value) throws(Release.Server.Cause) -> Value {
            do throws(Git.Client.Error) { return try make() } catch { throw cause(error) }
        }

        static func cause(_ error: Git.Client.Error) -> Release.Server.Cause {
            guard case .command(let arguments, let termination, let stdout, let stderr) = error else { return .init("\(error)") }
            let output = Process.Output(status: termination, stdout: stdout, stderr: stderr)
            return .init("git \(arguments.joined(separator: " ")):\n\(output.cause.text)")
        }
    }
#endif
