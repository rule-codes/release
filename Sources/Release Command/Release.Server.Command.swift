#if Command
    public import Command
    public import Release_Clever
    public import Release_Server
    import Environment
    import File_System
    import File_System_Interface
    import Kernel_File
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
            _ server: @autoclosure () throws(Release.Server.Cause) -> Release.Server,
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
            let release: Release.Server
            do throws(Release.Server.Cause) { release = try server() } catch {
                print("error: the server's release names a value that is not valid: \(error.text)")
                Process.Exit.normal(1)
            }
            guard let home = Environment.read("HOME").flatMap({ try? Path::Path(validating: $0) }) else {
                print("error: HOME is not set, and the release clone is under it")
                Process.Exit.normal(1)
            }
            let program = Release.Server.Program(running: .spawn, path: path(existing: Environment.read("PATH"), home: home))
            if let package = (try? Path::Path(validating: file)).flatMap(Self.package(of:)) {
                update(package: package, program: program)
            }
            let machine: Release.Server.Machine
            do throws(Release.Server.Cause) { machine = try Self.machine(for: release, on: application, home: home, program: program) } catch {
                print("error: " + error.text)
                Process.Exit.normal(1)
            }
            do throws(Release.Server.Failure) {
                _ = try await release.run(machine)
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
            home: Path::Path,
            program: Release.Server.Program
        ) throws(Release.Server.Cause) -> Release.Server.Machine {
            let clock = _Concurrency.ContinuousClock()
            let began = clock.now
            guard let name = clone(of: server.repository) else { throw .init("\(server.repository) names no repository to clone") }
            let clone = home / ("Library/Caches" as Path::Path) / name
            let package = server.folder.map { clone / $0 } ?? clone
            let deploy: Path::Path
            let releases: Path::Path
            do throws(Path::Path.Error) {
                deploy = try Path::Path(validating: clone.string + ".deploy")
                releases = try Path::Path(validating: clone.string + ".releases")
            } catch {
                throw .init("the folders beside the clone \(clone): \(error)")
            }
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
                host: .clever(application, folder: deploy, program: program, write: write, read: read),
                queue: .files(releases),
                pause: { duration in
                    // swift-linter:disable:next try optional
                    // REASON: a clock's sleep throws untyped, and a cancelled wait only ends the pause early.
                    try? await clock.sleep(for: duration)
                },
                log: { print($0) },
                elapsed: { began.duration(to: clock.now) }
            )
        }

        static func write(_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) {
            do {
                try File.System.Writing.system.write(
                    Swift.Array(text.utf8).map(Byte.init(bitPattern:)),
                    to: path,
                    intermediates: .created,
                    options: .init()
                )
            } catch {
                throw .init("\(path) was not written: \(error)")
            }
        }

        static func read(_ path: Path::Path) -> Swift.String? {
            guard let bytes = try? File.System.Reading.system.bytes(at: path) else { return nil }
            return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
        }

        package static func testing(_ read: (Swift.String) -> Swift.String?) -> [Environment.Name: Swift.String] {
            let names = ["USER", "LOGNAME", "POSTGRES_HOST", "POSTGRES_PORT", "POSTGRES_USER", "POSTGRES_DB", "POSTGRES_SSLMODE", "POSTGRES_SSLROOTCERT"]
            var found: [Environment.Name: Swift.String] = [:]
            for text in names {
                guard let name = Environment.Name(rawValue: text), let value = read(text), !value.isEmpty else { continue }
                found[name] = value
            }
            return found
        }

        public static func path(existing: Swift.String?, home: Path::Path) -> [Path::Path] {
            var entries = (existing ?? "").split(separator: ":").compactMap { try? Path::Path(validating: Swift.String($0)) }
            let standard: [Path::Path] = ["/opt/homebrew/bin", "/usr/local/bin", home / (".local/bin" as Path::Path), "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            for directory in standard where !entries.contains(directory) {
                entries.append(directory)
            }
            return entries
        }

        public static func clone(of repository: IETF.RFC.`3986`.URI) -> Path::Path? {
            guard let last = repository.path?.filter({ !$0.isEmpty }).last else { return nil }
            let name = last.hasSuffix(".git") ? Swift.String(last.dropLast(4)) : last
            return try? Path::Path(validating: name)
        }

        public static func swift(_ version: Version.Semantic, home: Path::Path) -> Path::Path {
            let installed = home / ("Library/Developer/Toolchains" as Path::Path)
            guard let toolchain = try? installed.appending("swift-\(version)-RELEASE.xctoolchain") else { return "/usr/bin/swift" }
            let swift = toolchain / ("usr/bin/swift" as Path::Path)
            guard File.System.Reading.system.exists(at: swift) else { return "/usr/bin/swift" }
            return swift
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
                    resolution, takes the test result of main's head from census or else runs the tests once, builds \
                    the static Linux binary once, builds the image, checks it with the server's own \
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
