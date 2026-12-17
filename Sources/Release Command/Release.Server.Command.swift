#if Command
    public import Command
    public import Release_Clever
    public import Release_Server
    import Environment
    import File_System
    import File_System_Interface
    import Path
    import Process
    import Process_Interface
    import Release_Docker

    extension Release.Server {
        public struct Command: Sendable, Equatable {
            public init() {}
        }
    }

    extension Release.Server.Command {
        public static func main(
            arguments: [Swift.String]? = nil,
            _ server: Release.Server,
            on application: Release.Server.Host.Clever,
            source file: Swift.String = #filePath
        ) async -> Never {
            do throws(Command::Command.Error) {
                _ = try parse(arguments ?? Array(CommandLine.arguments.dropFirst()))
            } catch {
                if case .helpRequested = error {
                    print(help, terminator: "")
                } else {
                    print(Command::Command.Diagnostic.message(for: error))
                }
                Process.Exit.normal(Command::Command.Diagnostic.exit(for: error).code)
            }
            let home = Environment.read("HOME") ?? ""
            guard !home.isEmpty else {
                print("error: HOME is not set, and the release clone is under it")
                Process.Exit.normal(1)
            }
            let program = Release.Server.Program(running: .spawn, path: path(existing: Environment.read("PATH"), home: home))
            update(package: Self.package(of: file), program: program)
            do throws(Release.Server.Failure) {
                _ = try await server.run(machine(for: server, on: application, home: home, program: program))
                Process.Exit.normal(0)
            } catch {
                if case .replaced = error {
                    print("not released: " + error.reason)
                    Process.Exit.normal(0)
                }
                print("error: " + error.reason)
                Process.Exit.normal(1)
            }
        }

        public static func parse(_ arguments: [Swift.String]) throws(Command::Command.Error) -> Self {
            try Command::Command.parse(Self.self, from: arguments, initial: Self())
        }

        public static var help: Swift.String {
            var text = ""
            Command::Command.Help<Self>().serialize(schema, into: &text)
            return text
        }

        package static func machine(
            for server: Release.Server,
            on application: Release.Server.Host.Clever,
            home: Swift.String,
            program: Release.Server.Program
        ) -> Release.Server.Machine {
            let clock = _Concurrency.ContinuousClock()
            let began = clock.now
            let clone = "\(home)/Library/Caches/\(clone(of: server.repository))"
            let package = server.folder.isEmpty ? clone : clone + "/" + server.folder
            return Release.Server.Machine(
                source: .git(server, clone: clone),
                builder: .swift(
                    server,
                    package: package,
                    home: home,
                    swift: swift(server.toolchain.version, home: home),
                    testing: testing { Environment.read($0) },
                    program: program
                ),
                registry: .docker(server, package: package, program: program),
                engine: .docker(program),
                web: .network,
                host: .clever(application, folder: clone + ".deploy", program: program, write: write, read: read),
                queue: .files(clone + ".releases"),
                pause: { duration in
                    // swift-linter:disable:next try optional
                    // REASON: a clock's sleep throws untyped, and a cancelled wait only ends the pause early.
                    try? await clock.sleep(for: duration)
                },
                log: { print($0) },
                elapsed: { began.duration(to: clock.now) },
                gate: .github(server, clone: clone, program: program)
            )
        }

        static func write(_ text: Swift.String, _ path: Swift.String) throws(Release.Server.Cause) {
            do {
                try File.System.Writing.system.write(
                    Swift.Array(text.utf8).map(Byte.init(bitPattern:)),
                    to: try File.Path(validating: path),
                    intermediates: .created,
                    options: .init()
                )
            } catch {
                throw .init("\(path) was not written: \(error)")
            }
        }

        static func read(_ path: Swift.String) -> Swift.String? {
            guard let file = try? File.Path(validating: path), let bytes = try? File.System.Reading.system.bytes(at: file) else { return nil }
            return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
        }

        package static func testing(_ read: (Swift.String) -> Swift.String?) -> [Swift.String] {
            let names = ["USER", "LOGNAME", "POSTGRES_HOST", "POSTGRES_PORT", "POSTGRES_USER", "POSTGRES_DB", "POSTGRES_SSLMODE", "POSTGRES_SSLROOTCERT"]
            return names.compactMap { name in
                guard let value = read(name), !value.isEmpty else { return nil }
                return name + "=" + value
            }
        }

        public static func path(existing: Swift.String?, home: Swift.String) -> Swift.String {
            var entries = (existing ?? "").split(separator: ":").map(Swift.String.init).filter { !$0.isEmpty }
            for directory in ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"] where !entries.contains(directory) {
                entries.append(directory)
            }
            return entries.joined(separator: ":")
        }

        public static func clone(of repository: Swift.String) -> Swift.String {
            var name = repository[...]
            while name.hasSuffix("/") { name = name.dropLast() }
            if let slash = name.lastIndex(of: "/") { name = name[name.index(after: slash)...] }
            if name.hasSuffix(".git") { name = name.dropLast(4) }
            return Swift.String(name)
        }

        public static func swift(_ version: Swift.String, home: Swift.String) -> Swift.String {
            let installed = "\(home)/Library/Developer/Toolchains/swift-\(version)-RELEASE.xctoolchain/usr/bin/swift"
            guard let path = try? File.Path(validating: installed), File.System.Reading.system.exists(at: path) else { return "/usr/bin/swift" }
            return installed
        }
    }

    extension Release.Server.Command: Command::Command.`Protocol` {
        public static var configuration: Command::Command.Configuration {
            Command::Command.Configuration(
                name: "release",
                abstract: "Release this server: the latest main with the latest main of every dependency, deployed and healthy.",
                discussion: """
                    Updates this command first, and runs its new build when rule-codes/release moved. Makes the release \
                    clone exactly main, resolves afresh and waits until each new pin is ten minutes old, commits the \
                    resolution, builds the static Linux binary once, takes the test result of main's head from census or \
                    else runs the tests once after the build, builds the image, checks it with the server's own \
                    requests, pushes it by digest and hands it to the Clever Cloud application. Once the application \
                    started the deployment, the resolution is pushed to main; then the release waits for the deployment \
                    and the health address. A failure names its cause: the host refused the image, started no \
                    deployment, stopped it, or runs it unhealthy. Nothing is put back after a deployment, because the \
                    new version may have migrated the database. Needs docker running and logged in to the registry, \
                    and the Clever CLI logged in.
                    """
            )
        }

        public static var schema: Command::Command.Schema.Definition<Self> {
            Command::Command.Schema.Definition<Self> {}
        }

        public mutating func run() async throws(Command::Command.Error) {}
    }
#endif
