#if Command
    import File_System
    import File_System_Interface
    import Process
    import Process_Interface
    import Synchronization
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    final class Tools: Sendable {
        struct State: Sendable {
            var ran: [Swift.String] = []
            var answers: [(start: Swift.String, output: Process.Output)] = []
        }

        // SAFETY: a Mutex, not an actor: a program is a synchronous closure, and none awaits while it holds these fields.
        let state = Mutex(State())

        let folder: Path::Path

        static let shell = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])

        init() {
            let made = Swift.String(Self.shell.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))
            guard let folder = Path::Path(checking: made) else { fatalError("no folder for the test: \(made)") }
            self.folder = folder
        }

        deinit { _ = Self.shell.run(["rm", "-rf", folder.string]) }

        static func output(_ code: Int32 = 0, _ text: Swift.String = "", error: Swift.String = "") -> Process.Output {
            .init(status: .exited(code: code), stdout: Swift.Array(text.utf8), stderr: Swift.Array(error.utf8))
        }

        func answer(_ start: Swift.String, _ output: Process.Output) { state.withLock { $0.answers.insert((start, output), at: 0) } }

        var ran: [Swift.String] { state.withLock { $0.ran } }

        func path(_ relative: Swift.String) throws -> Path::Path { try #require(Path::Path(checking: "\(folder)/\(relative)")) }

        func write(_ relative: Swift.String, _ text: Swift.String) throws { try Release.Server.Command.write(text, path(relative)) }

        func put(_ relative: Swift.String, _ text: Swift.String) {
            guard let path = Path::Path(checking: "\(folder)/\(relative)") else { return }
            do throws(Release.Server.Cause) { try Release.Server.Command.write(text, path) } catch { Issue.record(error) }
        }

        func text(_ relative: Swift.String) throws -> Swift.String? { Release.Server.Command.read(try path(relative)) }

        static func plain(_ arguments: [Swift.String]) -> Swift.String {
            guard arguments.first == "env" else { return arguments.joined(separator: " ") }
            return arguments.dropFirst(2).drop { $0.contains("=") }.joined(separator: " ")
        }

        func program(_ act: @escaping @Sendable (Swift.String) -> Void = { _ in }) -> Process.Program {
            Process.Program(
                running: .init { input throws(Process.Error) in
                    let line = Self.plain(Swift.Array(input.configuration.arguments.dropFirst()))
                    let answer = self.state.withLock { state in
                        state.ran.append(line)
                        return state.answers.first { line.hasPrefix($0.start) }?.output
                    }
                    act(line)
                    if let answer { return answer }
                    guard ["git", "sh", "mkdir", "find", "ls"].contains(line.split(separator: " ").first.map(Swift.String.init)) else { return Self.output() }
                    return try Process.Running.spawn(input.configuration)
                },
                path: ["/usr/bin", "/bin"]
            )
        }

        static func pins(_ pins: [Swift.String: Swift.String], at location: Swift.String = "https://example.com") -> Swift.String {
            let entries = pins.sorted { $0.key < $1.key }.map {
                #"{"identity":"\#($0.key)","kind":"remoteSourceControl","location":"\#(location)/\#($0.key)","state":{"branch":"main","revision":"\#($0.value)"}}"#
            }
            return #"{"originHash":"x","pins":[\#(entries.joined(separator: ","))],"version":3}"#
        }

        static func server(folder: Path::Path? = nil, repository: Swift.String = "https://github.com/owner/product.git", own: [Package.Resolution.Reference.Identity] = []) throws -> Release.Server {
            Release.Server(
                product: "product",
                repository: try IETF.RFC.`3986`.URI(repository),
                image: try OCI.Distribution.Reference("ghcr.io/owner/product"),
                health: try IETF.RFC.`3986`.URI("https://product.example/health"),
                toolchain: try .static644,
                platform: try OCI.Image.Platform("linux/amd64"),
                database: nil,
                folder: folder,
                own: own
            )
        }

        static func given() throws(Release.Server.Cause) -> Release.Server {
            do { return try server() } catch { throw .init("\(error)") }
        }

        static func unnamed() throws(Release.Server.Cause) -> Release.Server { throw .init("this server names no value") }

        static var services: Release.Server.Command.Services {
            .init(
                host: .init(
                    running: { _ in nil },
                    deploy: { _ throws(Release.Server.Cause) in throw .init("this test has no host") },
                    deployments: { _ throws(Release.Server.Cause) in [] },
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") },
                    database: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
                ),
                registry: .init(
                    kept: { _ in nil },
                    build: { _ throws(Release.Server.Cause) in },
                    push: { input throws(Release.Server.Cause) in input.tag },
                    prune: { _ in },
                    settle: { _ throws(Release.Server.Cause) in },
                    healthy: { _ in [] }
                ),
                engine: .init(
                    network: { _ throws(Release.Server.Cause) in },
                    start: { _ throws(Release.Server.Cause) in },
                    execute: { _ throws(Release.Server.Cause) in "" },
                    run: { _ throws(Release.Server.Cause) in "" },
                    address: { _ in nil },
                    state: { _ in .stopped },
                    log: { _ in "" },
                    remove: { _ in }
                )
            )
        }

        static func machine(
            healthy: [OCI.Distribution.Reference] = [],
            record: Release.Server.Record = .recorded,
            stopped: Swift.Bool = false
        ) throws -> Release.Server.Machine {
            let head = try Git.Object.ID(Swift.String(repeating: "a1", count: 20))
            let made = try Git.Object.ID(Swift.String(repeating: "b2", count: 20))
            let services = Self.services
            // SAFETY: a Mutex, not an actor: the closure that writes it is synchronous.
            let deployed = Mutex(0)
            return Release.Server.Machine(
                source: .init(
                    prepare: { _ in .init(head: head) },
                    commit: { _ in .init(id: made) },
                    join: { _ in },
                    contains: { _ in record == .recorded },
                    checkout: { _ in },
                    place: { _ in },
                    head: { _ in head },
                    resolved: { _ in Self.pins(["json": "\(head)"]) },
                    manifest: { _ in nil },
                    migrating: { _ in nil },
                    record: { _ in record }
                ),
                builder: .init(resolve: { _ in [] }, fetch: { _ in }, clear: { _ in }, build: { _ in }, page: { _ in }, test: { _ in }, require: { _ in }),
                registry: .init(
                    kept: { _ in nil },
                    build: { _ in },
                    push: { input in input.tag },
                    prune: { _ in },
                    settle: { _ in },
                    healthy: { _ in healthy }
                ),
                engine: services.engine,
                web: .init { _ in .init(status: .ok) },
                host: .init(
                    running: { _ in nil },
                    deploy: { _ in
                        deployed.withLock { $0 += 1 }
                        return .init(commit: made, said: "")
                    },
                    deployments: { _ in
                        (0..<deployed.withLock { $0 }).map { .init(id: .init(_unchecked: "d\($0)"), commit: made, state: .running) }
                    },
                    address: { _ throws(Release.Server.Cause) in throw .init("this test has no database") },
                    database: { _ throws(Release.Server.Cause) in throw .init("this test has no database") }
                ),
                publisher: .init { _ in .tokenless },
                queue: .init(take: { _ in 1 }, others: { _ in [] }, move: { _ in true }, end: { _ in }, stopped: { _ in stopped }, give: { _ in }),
                now: { .init(secondsSinceUnixEpoch: 0) },
                pause: { _ in },
                log: { _ in }
            )
        }

        static let digest = "sha256:" + Swift.String(repeating: "ab", count: 32)
    }
#endif
