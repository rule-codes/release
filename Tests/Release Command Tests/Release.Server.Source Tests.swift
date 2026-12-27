#if Command
    import Git
    import Git_Client
    import Synchronization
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
                    build: { _ throws(Release.Server.Cause) in
                        do throws(Git.Client.Error) {
                            let head = try Git.Client().head(at: clone)
                            built.withLock { $0.append(head) }
                        } catch {
                            throw .init("\(error)")
                        }
                    },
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
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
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
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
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
    }
#endif
