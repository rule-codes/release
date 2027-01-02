#if Command
    import Git
    import Git_Client
    import Process
    import Process_Interface
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Publisher Tests` {
        static let token = "invented-token"
        static let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])

        struct Repositories {
            let folder: Path::Path
            let publication: Release.Server.Publication

            var bare: Path::Path { folder / ("remote/texts" as Path::Path) }

            init() throws {
                let folder = try #require(Path::Path(checking: Swift.String(program.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))))
                self.folder = folder
                publication = .init(
                    repository: try IETF.RFC.`3986`.URI("file://\(folder)/remote/texts"),
                    files: [.init(path: "terms.md", arguments: ["terms"])],
                    subject: ["version"],
                    token: .init(service: "texts-release", account: "texts")
                )
                let script = """
                    set -e
                    git init --quiet --bare --initial-branch=main remote/texts
                    git clone --quiet "file://$PWD/remote/texts" clones/texts
                    cd clones/texts
                    git config user.name Someone
                    git config user.email someone@example.com
                    git config commit.gpgsign false
                    git checkout --quiet -B main
                    printf 'first\\n' > terms.md
                    git add terms.md
                    git commit --quiet --message 'Version of 1 May 2026'
                    git push --quiet origin main
                    """
                let made = program.run(["sh", "-c", script], in: folder)
                try #require(made.succeeded, "\(made.said)")
            }

            func publish(_ text: Swift.String, token: Swift.String? = `Release.Server.Publisher Tests`.token) throws(Release.Server.Cause) -> Release.Server.Published {
                let publisher = Release.Server.Publisher.git(in: folder / ("clones" as Path::Path)) { _ in token }
                return try publisher.publish(["terms.md": text], subject: "Version of 2 May 2026", to: publication)
            }

            var subjects: [Swift.String] {
                program.run(["git", "log", "--format=%s", "main"], in: bare).output.split(separator: "\n").map(Swift.String.init)
            }

            func remove() { _ = program.run(["rm", "-rf", folder.string]) }
        }

        @Test
        func `files that did not change make no commit`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            #expect(try repositories.publish("first\n") == .unchanged)
            #expect(repositories.subjects == ["Version of 1 May 2026"])
        }

        @Test
        func `a file that changed makes one commit with the subject, and the next release makes none`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            let head = try repositories.publish("second\n")
            #expect(repositories.subjects == ["Version of 2 May 2026", "Version of 1 May 2026"])
            #expect(try head == .committed(Git.Client().head("main", at: repositories.bare)))
            #expect(Self.program.run(["git", "show", "main:terms.md"], in: repositories.bare).output == "second\n")
            #expect(try repositories.publish("second\n") == .unchanged)
        }

        @Test
        func `without a token nothing is pushed`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            #expect(try repositories.publish("second\n", token: nil) == .tokenless)
            #expect(repositories.subjects == ["Version of 1 May 2026"])
        }

        @Test
        func `a refused push says why without the token, leaves no file that holds it, and the next release pushes`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            let hook = "printf '#!/bin/sh\\nenv\\necho refused by the hook\\nexit 1\\n' > hooks/pre-receive; chmod +x hooks/pre-receive; git config core.hooksPath \"$PWD/hooks\""
            #expect(Self.program.run(["sh", "-c", hook], in: repositories.bare).succeeded)
            let cause = #expect(throws: Release.Server.Cause.self) { try repositories.publish("second\n") }
            #expect(cause?.text.contains("refused by the hook") == true)
            #expect(cause?.text.contains(Self.token) == false)
            #expect(Self.program.run(["grep", "-r", Self.token, "."], in: repositories.folder).status == .exited(code: 1))
            #expect(repositories.subjects == ["Version of 1 May 2026"])

            #expect(Self.program.run(["rm", "hooks/pre-receive"], in: repositories.bare).succeeded)
            _ = try repositories.publish("second\n")
            #expect(repositories.subjects == ["Version of 2 May 2026", "Version of 1 May 2026"])
        }

        @Test
        func `a publication that cannot be cloned, or whose file has no name, is not published`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            let publisher = Release.Server.Publisher.git(in: repositories.folder / ("clones" as Path::Path)) { _ in Self.token }
            func cause(_ repository: Swift.String, _ texts: [Git.Path: Swift.String] = [:]) throws -> Swift.String {
                let publication = Release.Server.Publication(
                    repository: try IETF.RFC.`3986`.URI(repository),
                    files: [],
                    subject: [],
                    token: repositories.publication.token
                )
                do throws(Release.Server.Cause) { _ = try publisher.publish(texts, subject: "x", to: publication) } catch { return error.text }
                return "published"
            }
            #expect(try cause("file:///") == "file:/// names no repository to clone")
            #expect(try cause("file://\(repositories.folder)/none").hasPrefix("git clone "))
            #expect(try cause("file://\(repositories.bare)", [.init("a\tb"): "x"]) == "a\tb is no path of a file")
        }

        @Test
        func `the same texts are published once`() throws {
            let repositories = try Repositories()
            defer { repositories.remove() }
            func holds(_ publisher: Release.Server.Publisher, _ text: Swift.String) throws -> Swift.Bool {
                try Release.Server.Publisher.Laws.repetition(publisher, ["terms.md": text], subject: "Version of 2 May 2026", to: repositories.publication)
            }
            let folder = repositories.folder / ("clones" as Path::Path)
            #expect(try holds(.git(in: folder) { _ in Self.token }, "second\n"))
            #expect(repositories.subjects == ["Version of 2 May 2026", "Version of 1 May 2026"])
            #expect(try holds(.git(in: folder) { _ in nil }, "third\n"))
            let commit = try Git.Object.ID(Swift.String(repeating: "a1", count: 20))
            #expect(try !holds(.init { _ in .committed(commit) }, "third\n"))
        }
    }
#endif
