#if Command
    import File_System
    import File_System_Interface
    import Git
    import Git_Client
    import Keychain_Process
    import Kernel_File
    import Path

    extension Release.Server.Publisher {
        static func git(
            in folder: Path::Path,
            client: Git.Client = Git.Client(),
            writing: File.System.Writing = .system,
            token: @escaping @Sendable (Keychain.Item) throws(Release.Server.Cause) -> Swift.String?
        ) -> Self {
            Self(publish: { input throws(Release.Server.Cause) in
                let publication = input.publication
                guard let password = try token(publication.token) else { return .tokenless }
                let credential = Git.Credential(name: Self.name, password: password)
                guard let name = Release.Server.Command.clone(of: publication.repository) else { throw .init("\(publication.repository) names no repository to clone") }
                let root = folder / name
                let refs = try Release.Server.Source.refs(publication.branch)
                do throws(Git.Client.Error) {
                    _ = try Release.Server.Source.exact("\(publication.repository)", refs, at: root, client)
                } catch {
                    throw Release.Server.Source.cause(error)
                }
                for (path, text) in input.texts {
                    guard let relative = Path::Path(checking: "\(path)") else { throw .init("\(path) is no path of a file") }
                    try Release.Server.Command.write(text, root / relative, writing)
                }
                do throws(Git.Client.Error) {
                    try client.add(forcing: input.texts.keys.sorted(), at: root)
                    let differs = try !client.staged(at: root).isEmpty
                    let commit = try differs ? client.commit(message: input.subject, at: root) : client.head(at: root)
                    try client.push(commit, to: "origin", as: refs.branch, credential: credential, at: root)
                    return differs ? .committed(commit) : .unchanged
                } catch {
                    throw Release.Server.Source.cause(error)
                }
            })
        }

        static let name = "x-access-token"

        @Sendable
        static func keychain(_ item: Keychain.Item) throws(Release.Server.Cause) -> Swift.String? {
            #if os(macOS)
                do throws(Keychain.Error) {
                    return try item.tool.read()
                } catch {
                    throw .init("the login keychain could not read the item of service \(item.service): status \(error.status)")
                }
            #else
                return nil
            #endif
        }
    }
#endif
