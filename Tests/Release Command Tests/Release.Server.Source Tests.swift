#if Command
    import Git
    import Git_Client
    import Synchronization
    import File_System_Interface
    import File_System
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Source Tests` {
        @Test
        func `the pins and the manifest are those of the server's folder, and a changed file of the clone is discarded by name`() throws {
            let tools = Tools()
            let made = Tools.shell.run(
                [
                    "sh", "-ec",
                    """
                    git init -q -b main origin; cd origin; mkdir host
                    git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    echo pins > host/Package.resolved; echo manifest > host/Package.swift; git add -f .; git commit -qm one
                    """,
                ],
                in: tools.folder
            )
            try #require(made.succeeded, "\(made.error)")
            let server = try Tools.server(folder: "host", repository: "file://\(tools.folder)/origin")
            let source = Release.Server.Source.git(server, clone: try tools.path("clone"))
            let first = try source.prepare()
            #expect(source.resolved(at: first.head) == "pins\n")
            #expect(source.manifest(at: first.head) == "manifest\n")
            #expect(try source.head(of: server.repository) == first.head)
            try tools.write("clone/host/Package.swift", "changed")
            #expect(try source.prepare().discarded == ["host/Package.swift"])
            #expect(throws: Release.Server.Cause.self) { try source.head(of: .init("file://\(tools.folder)/none")) }
        }

        @Test
        func `the file of migration names is the one in the release package of the released commit`() throws {
            let tools = Tools()
            let made = Tools.shell.run(
                [
                    "sh", "-ec",
                    """
                    git init -q -b main origin; cd origin; mkdir -p host/release/Sources/release
                    git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    echo 'app.migrations: Version 2' > host/release/Migrating.txt; git add -f .; git commit -qm one
                    """,
                ],
                in: tools.folder
            )
            try #require(made.succeeded, "\(made.error)")
            let server = try Tools.server(folder: "host", repository: "file://\(tools.folder)/origin")
            let migrating = Release.Server.Command.migrating(beside: try tools.path("origin/host/release/Sources/release/main.swift"))
            #expect(migrating == "host/release/Migrating.txt")
            #expect(Release.Server.Command.migrating(beside: "/no/such/release/Sources/release/main.swift") == nil)
            let source = Release.Server.Source.git(server, clone: try tools.path("clone"), migrating: migrating)
            let head = try source.prepare().head
            #expect(try source.migrating(at: head)?.migrations == [.init("app.migrations: Version 2")])
            let without = Release.Server.Source.git(server, clone: try tools.path("clone"), migrating: "host/Migrating.txt")
            #expect(try without.migrating(at: head) == nil)
        }

        @Test
        func `an update whose main moves during the test ends in a tested pair on main, and naming it releases exactly it`() async throws {
            let tools = Tools()
            let old = Swift.String(repeating: "a1", count: 20)
            let new = Swift.String(repeating: "b2", count: 20)
            let later = Swift.String(repeating: "c3", count: 20)
            @Sendable func shell(_ script: Swift.String) -> Swift.Bool {
                Tools.shell.run(["sh", "-ec", script], in: tools.folder).succeeded
            }
            try tools.write("work/Package.resolved", Tools.pins(["json": old]))
            try #require(
                shell(
                    """
                    cd work; git init -q -b main; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    git add -f .; git commit -qm one; git clone -q --bare . ../origin.git; git remote add origin ../origin.git
                    """
                )
            )
            let server = Release.Server(
                product: "product",
                repository: try IETF.RFC.`3986`.URI("file://\(tools.folder)/origin.git"),
                image: try OCI.Distribution.Reference("ghcr.io/owner/product"),
                health: try IETF.RFC.`3986`.URI("https://product.example/health"),
                toolchain: try .static644,
                platform: try OCI.Image.Platform("linux/amd64"),
                database: nil,
                own: ["json"]
            )
            let clone = try tools.path("clone")
            let source = Release.Server.Source.git(server, clone: clone)
            _ = try source.prepare()
            try #require(shell("cd clone; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false"))
            tools.put("moved.json", Tools.pins(["json": later]))

            // SAFETY: a Mutex, not an actor: the closure that writes it is synchronous.
            let built = Mutex<[Git.Object.ID]>([])
            // SAFETY: a Mutex, not an actor: the closure that writes it is synchronous.
            let deployed = Mutex<Git.Object.ID?>(nil)
            let services = Tools.services
            let machine = Release.Server.Machine(
                source: source,
                builder: .init(
                    resolve: { _ throws(Release.Server.Cause) in
                        let text = Tools.pins(["json": new])
                        tools.put("clone/Package.resolved", text)
                        return Release.Server.Pin.pins(in: text)
                    },
                    fetch: { _ throws(Release.Server.Cause) in },
                    clear: { _ in },
                    build: { _ throws(Release.Server.Cause) in
                        do throws(Git.Client.Error) {
                            let head = try Git.Client().head(at: clone)
                            built.withLock { $0.append(head) }
                        } catch {
                            throw .init("\(error)")
                        }
                    },
                    page: { _ throws(Release.Server.Cause) in },
                    test: { _ throws(Release.Server.Cause) in
                        guard shell("cd work; cp ../moved.json Package.resolved; git add -f .; git commit -qm two; git push -q origin main") else {
                            throw .init("main did not move")
                        }
                    },
                    require: { _ throws(Release.Server.Cause) in }
                ),
                registry: services.registry,
                engine: services.engine,
                web: .init { _ in .init(status: .init(200)) },
                host: .init(
                    running: { _ in nil },
                    deploy: { _ throws(Release.Server.Cause) in
                        let commit: Git.Object.ID
                        do { commit = try Git.Object.ID(old) } catch { throw .init("\(error)") }
                        deployed.withLock { $0 = commit }
                        return .init(commit: commit, said: "")
                    },
                    deployments: { _ throws(Release.Server.Cause) in
                        deployed.withLock { commit in commit.map { [.init(id: .init(_unchecked: "d1"), commit: $0, state: .running)] } ?? [] }
                    },
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") },
                    database: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
                ),
                publisher: .init { _ throws(Release.Server.Cause) in throw .init("this server publishes nothing") },
                queue: .init(
                    take: { _ in nil },
                    others: { _ in [] },
                    move: { _ in false },
                    end: { _ in },
                    stopped: { _ in false },
                    give: { _ in }
                ),
                now: { .realtime() },
                pause: { _ in },
                log: { _ in }
            )

            #expect(try await server.update(machine) == .recorded)

            let tested = try #require(built.withLock { $0.first })
            _ = try source.prepare()
            let main = try source.head(of: server.repository)
            #expect(source.contains(tested, in: main))
            #expect(source.resolved(at: main) == Tools.pins(["json": later]))
            #expect(source.resolved(at: tested) == Tools.pins(["json": new]))

            let outcome = try await server.run(machine, .at(tested))

            #expect(outcome.commit == tested)
            #expect(built.withLock { $0.last } == tested)
            #expect(try source.head(of: server.repository) == main)
        }

        @Test(arguments: [false, true])
        func `the commit a release builds from is on main when it is over, whether main moved during the build or not`(_ moving: Swift.Bool) async throws {
            let tools = Tools()
            let old = Swift.String(repeating: "a1", count: 20)
            let new = Swift.String(repeating: "b2", count: 20)
            @Sendable func shell(_ script: Swift.String) -> Swift.Bool {
                Tools.shell.run(["sh", "-ec", script], in: tools.folder).succeeded
            }
            try tools.write("work/Package.resolved", Tools.pins(["json": old]))
            try #require(
                shell(
                    """
                    cd work; git init -q -b main; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    git add -f .; git commit -qm one; git clone -q --bare . ../origin.git; git remote add origin ../origin.git
                    """
                )
            )
            let server = Release.Server(
                product: "product",
                repository: try IETF.RFC.`3986`.URI("file://\(tools.folder)/origin.git"),
                image: try OCI.Distribution.Reference("ghcr.io/owner/product"),
                health: try IETF.RFC.`3986`.URI("https://product.example/health"),
                toolchain: try .static644,
                platform: try OCI.Image.Platform("linux/amd64"),
                database: nil,
                own: ["json"]
            )
            let clone = try tools.path("clone")
            let source = Release.Server.Source.git(server, clone: clone)
            _ = try source.prepare()
            try #require(shell("cd clone; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false"))

            // SAFETY: a Mutex, not an actor: the closure that writes it is synchronous.
            let built = Mutex<Git.Object.ID?>(nil)
            // SAFETY: a Mutex, not an actor: the closure that writes it is synchronous.
            let deployed = Mutex<Git.Object.ID?>(nil)
            let services = Tools.services
            let machine = Release.Server.Machine(
                source: source,
                builder: .init(
                    resolve: { _ throws(Release.Server.Cause) in
                        let text = Tools.pins(["json": new])
                        tools.put("clone/Package.resolved", text)
                        return Release.Server.Pin.pins(in: text)
                    },
                    fetch: { _ throws(Release.Server.Cause) in },
                    clear: { _ in },
                    build: { _ throws(Release.Server.Cause) in
                        do throws(Git.Client.Error) {
                            let head = try Git.Client().head(at: clone)
                            built.withLock { $0 = head }
                        } catch {
                            throw .init("\(error)")
                        }
                        guard moving else { return }
                        guard shell("cd work; echo moved > moved; git add moved; git commit -qm two; git push -q origin main") else { throw .init("main did not move") }
                    },
                    page: { _ throws(Release.Server.Cause) in },
                    test: { _ throws(Release.Server.Cause) in },
                    require: { _ throws(Release.Server.Cause) in }
                ),
                registry: services.registry,
                engine: services.engine,
                web: .init { _ in .init(status: .init(200)) },
                host: .init(
                    running: { _ in nil },
                    deploy: { _ throws(Release.Server.Cause) in
                        let commit: Git.Object.ID
                        do { commit = try Git.Object.ID(old) } catch { throw .init("\(error)") }
                        deployed.withLock { $0 = commit }
                        return .init(commit: commit, said: "")
                    },
                    deployments: { _ throws(Release.Server.Cause) in
                        deployed.withLock { commit in commit.map { [.init(id: .init(_unchecked: "d1"), commit: $0, state: .running)] } ?? [] }
                    },
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") },
                    database: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
                ),
                publisher: .init { _ throws(Release.Server.Cause) in throw .init("this server publishes nothing") },
                queue: .init(
                    take: { _ in nil },
                    others: { _ in [] },
                    move: { _ in false },
                    end: { _ in },
                    stopped: { _ in false },
                    give: { _ in }
                ),
                now: { .realtime() },
                pause: { _ in },
                log: { _ in }
            )

            let outcome = try await server.run(machine)

            let stated = try #require(built.withLock { $0 })
            let client = Git.Client()
            _ = try source.prepare()
            let main = try source.head(of: server.repository)
            #expect(outcome.commit == stated)
            #expect(outcome.pins == .recorded)
            #expect(try client.ancestor(stated, of: main, at: clone))
            #expect((main == stated) != moving)
            #expect(source.resolved(at: main) == Tools.pins(["json": new]))
        }

        struct Origin {
            let tools = Tools()
            let server: Release.Server
            let source: Release.Server.Source
            let first: Git.Object.ID
            let second: Git.Object.ID
            let other: Git.Object.ID

            init() throws {
                let made = Tools.shell.run(
                    [
                        "sh", "-ec",
                        """
                        git init -q -b main work; cd work; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                        echo one > file; git add .; git commit -qm one; echo two > file; git commit -qam two
                        git clone -q --bare . ../origin.git; git --git-dir ../origin.git update-ref refs/heads/main "$(git rev-parse HEAD~1)"
                        other=$(git commit-tree 'HEAD~1^{tree}' -p HEAD~1 -m other); git push -q ../origin.git "$other:refs/kept/other"
                        git rev-parse HEAD~1 HEAD; echo "$other"
                        """,
                    ],
                    in: tools.folder
                )
                let ids = made.output.split(separator: "\n").compactMap { Git.Object.ID(rawValue: Swift.String($0)) }
                first = try #require(ids.first, "\(made.error)")
                second = try #require(ids.dropFirst().first)
                other = try #require(ids.dropFirst(2).first)
                server = try Tools.server(repository: "file://\(tools.folder)/origin.git")
                source = Release.Server.Source.git(server, clone: try tools.path("clone"))
                _ = try source.prepare()
                try #require(shell("git -C clone fetch -q ../work main"))
            }

            func shell(_ script: Swift.String) -> Swift.Bool { Tools.shell.run(["sh", "-ec", script], in: tools.folder).succeeded }

            func hook(_ script: Swift.String) -> Swift.Bool {
                tools.put("origin.git/hooks/pre-receive", "#!/bin/sh\n\(script)\nexit 1\n")
                return shell("chmod +x origin.git/hooks/pre-receive; git -C origin.git config core.hooksPath \"$PWD/origin.git/hooks\"")
            }
        }

        @Test
        func `a commit main holds already is recorded, and one main did not expect says where main is`() throws {
            let origin = try Origin()
            #expect(origin.source.record(origin.first, over: origin.second) == .recorded)
            #expect(origin.source.record(origin.second, over: origin.second) == .moved(origin.first))
            #expect(origin.source.record(origin.second, over: origin.first) == .recorded)
            #expect(try origin.source.head(of: origin.server.repository) == origin.second)
        }

        @Test
        func `a push main refuses gives the refusal, and where main moved meanwhile, its new head`() throws {
            let origin = try Origin()
            try #require(origin.hook("echo refused by the hook >&2"))
            guard case .refused(let cause) = origin.source.record(origin.second, over: origin.first) else {
                Issue.record("the push was not refused")
                return
            }
            #expect(cause.text.contains("refused by the hook"))
            try #require(origin.hook("env -u GIT_QUARANTINE_PATH git update-ref refs/heads/main \(origin.other)"))
            #expect(origin.source.record(origin.second, over: origin.first) == .moved(origin.other))
        }

        @Test
        func `what a clone does not hold is absent, and a program of git that cannot start is named`() throws {
            let origin = try Origin()
            let unknown = try Git.Object.ID(Swift.String(repeating: "a1", count: 20))
            #expect(!origin.source.contains(unknown, in: origin.first))
            #expect(origin.source.contains(origin.first, in: origin.second))
            #expect(origin.source.resolved(at: unknown) == nil)
            #expect(origin.source.manifest(at: unknown) == nil)
            #expect(throws: Release.Server.Cause("\(origin.first) holds no Package.resolved")) { try origin.source.place(origin.first) }
            #expect(throws: Release.Server.Cause.self) { try origin.source.place(unknown) }
            #expect(throws: Release.Server.Cause.self) { try origin.source.checkout(unknown) }
            #expect(throws: Release.Server.Cause.self) { try origin.source.join(unknown, to: origin.first) }
            let without = Release.Server.Source.git(origin.server, clone: try origin.tools.path("other"), client: .init(executable: "/no/such/git"))
            let cause = #expect(throws: Release.Server.Cause.self) { try without.prepare() }
            #expect(cause?.text.contains("/no/such/git") == true)
            #expect(without.resolved(at: origin.first) == nil)
            #expect(without.manifest(at: origin.first) == nil)
            try #require(origin.shell("rm -rf origin.git"))
            guard case .refused = origin.source.record(origin.second, over: origin.first) else {
                Issue.record("a repository that is gone recorded a commit")
                return
            }
        }

        @Test
        func `a folder that is no clone of the server is replaced, and one that cannot be removed stops the release`() throws {
            let origin = try Origin()
            let clone = try origin.tools.path("clone")
            try #require(origin.shell("rm -rf clone; git init -q clone"))
            #expect(try origin.source.prepare().replaced == "no repository")
            try #require(origin.shell("rm -rf clone; git init -q clone; touch clone/kept"))
            let system = File.System.Writing.system
            let kept = try origin.tools.path("none")
            let writing = File.System.Writing(
                write: { _ throws(File.System.Write.Atomic.Error) in },
                delete: { _ throws(File.System.Delete.Error) in try system.delete(at: kept, contents: .kept) },
                copy: { _ throws(File.System.Copy.Error) in },
                move: { _ throws(File.System.Move.Error) in }
            )
            #expect(throws: Git.Client.Error.self) {
                try Release.Server.Source.exact("\(origin.server.repository)", Release.Server.Source.main(), at: clone, Git.Client(), writing: writing)
            }
        }

        @Test
        func `the clone holds exactly the commit it was brought to, without what was changed in it`() throws {
            let origin = try Origin()
            func held() throws -> [Swift.String?] {
                [try origin.tools.text("clone/file"), "\(try Git.Client().head(at: origin.tools.path("clone")))"]
            }
            try origin.tools.write("clone/file", "changed")
            try #require(origin.shell("git -C origin.git update-ref refs/heads/main \(origin.second)"))
            #expect(try origin.source.prepare().head == origin.second)
            #expect(try held() == ["two\n", "\(origin.second)"])
            try origin.tools.write("clone/file", "changed")
            try origin.source.checkout(origin.first)
            #expect(try held() == ["one\n", "\(origin.first)"])

            try #require(origin.shell("git -C clone config user.name t; git -C clone config user.email t@example.com; git -C clone fetch -q origin refs/kept/other"))
            try origin.tools.write("clone/file", "changed")
            try origin.source.join(origin.other, to: origin.second)
            #expect(try origin.tools.text("clone/file") == "two\n")
            let parents = Tools.shell.run(["git", "log", "-1", "--format=%P"], in: try origin.tools.path("clone")).output
            #expect(parents == "\(origin.second) \(origin.other)\n")
        }

        private func pair(_ tools: Tools) throws -> (source: Release.Server.Source, older: Git.Object.ID) {
            let made = Tools.shell.run(
                [
                    "sh", "-ec",
                    """
                    git init -q -b main work; cd work
                    git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    echo old > Package.resolved; git add -f .; git commit -qm one
                    echo new > Package.resolved; git add -f .; git commit -qm two
                    git clone -q --bare . ../origin.git
                    """,
                ],
                in: tools.folder
            )
            try #require(made.succeeded, "\(made.error)")
            let server = try Tools.server(repository: "file://\(tools.folder)/origin.git")
            let source = Release.Server.Source.git(server, clone: try tools.path("clone"))
            _ = try source.prepare()
            let named = Tools.shell.run(
                ["sh", "-ec", "cd clone; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false; git rev-parse HEAD~1"],
                in: tools.folder
            )
            try #require(named.succeeded, "\(named.error)")
            return (source, try Git.Object.ID(Swift.String(named.output.trimming(where: \.isWhitespace))))
        }

        @Test
        func `a commit holds the pins placed in it and the commit before it, and none is made when nothing changed`() throws {
            let tools = Tools()
            let (source, older) = try pair(tools)
            #expect(try Release.Server.Source.Laws.commit(source, pins: older))
            let idle = Release.Server.Source(answering: Interface.Replaced(source, Release.Server.Source.Place.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Source.Laws.commit(idle, pins: older))
            let trusting = Release.Server.Source(answering: Interface.Replaced(source, Release.Server.Source.Contains.self) { _ in true })
            #expect(try !Release.Server.Source.Laws.commit(trusting, pins: older))
        }

        @Test
        func `a join holds both of its sides`() throws {
            let tools = Tools()
            let (source, older) = try pair(tools)
            #expect(try Release.Server.Source.Laws.join(source, pins: older))
            let idle = Release.Server.Source(answering: Interface.Replaced(source, Release.Server.Source.Join.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Source.Laws.join(idle, pins: older))
        }

        @Test
        func `a commit is recorded over the head it was made from, and a later record says what main became`() throws {
            let tools = Tools()
            let (source, older) = try pair(tools)
            let claiming = Release.Server.Source(answering: Interface.Replaced(source, Release.Server.Source.Record.self) { _ in .recorded })
            #expect(try !Release.Server.Source.Laws.record(claiming, pins: older))
            #expect(try Release.Server.Source.Laws.record(source, pins: older))
        }
    }
#endif
