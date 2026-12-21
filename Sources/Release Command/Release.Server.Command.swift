#if Command
    public import Command
    public import Release_Clever
    public import Release_Server
    import Environment
    import File_System
    import File_System_Interface
    import ISO_9945_Kernel_Time
    import Kernel
    import Kernel_File
    import Path
    import Process
    import Process_Interface
    import Release_Docker
    import Time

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
            let given = arguments ?? Array(CommandLine.arguments.dropFirst())
            let rollback = given == [Self.rollback]
            let stopping = given == [Self.stopping]
            do throws(Command::Command.Error) {
                _ = try parse(rollback || stopping ? [] : given)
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
            guard let home = Environment.read("HOME").flatMap({ Path::Path(checking: $0) }) else {
                print("error: HOME is not set, and the release clone is under it")
                Process.Exit.normal(1)
            }
            let program = Release.Program(running: .spawn, path: path(existing: Environment.read("PATH"), home: home))
            let log = Self.log(for: release, home: home)
            if let package = Path::Path(checking: file).flatMap(Self.package(of:)) {
                update(package: package, program: program, log: log)
            }
            let machine: Release.Server.Machine
            do throws(Release.Server.Cause) { machine = try Self.machine(for: release, on: application, home: home, program: program, log: log) } catch {
                Self.end(1, "error: " + error.text, log)
            }
            do throws(Release.Server.Failure) {
                if rollback { _ = try await release.rollback(machine) } else { _ = try await release.run(machine, to: stopping ? .image : .deployment) }
                Self.end(0, nil, log)
            } catch {
                if case .replaced = error { Self.end(0, "not released: " + error.reason, log) }
                if case .stopped = error { Self.end(0, "not released: " + error.reason, log) }
                Self.end(1, "error: " + error.reason, log)
            }
        }

        static func end(_ code: Int32, _ words: Swift.String?, _ log: Log) -> Never {
            if let words { log(words) }
            print(log.named)
            Process.Exit.normal(code)
        }

        static func log(for server: Release.Server, home: Path::Path) -> Log {
            if let continued = Environment.read(Log.continued).flatMap({ Path::Path(checking: $0) }) {
                return .opened(continued, continuing: true)
            }
            let folder = home / ("Library/Logs/release" as Path::Path)
            let file = clone(of: server.repository).flatMap {
                Log.file(in: folder, clone: $0, seconds: Time.Instant.realtime().seconds, process: "\(Kernel.Process.current)")
            }
            return .opened(file, continuing: false)
        }

        public static let rollback = "rollback"

        public static let stopping = "dry-run"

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
            program: Release.Program,
            log: Log = Log(file: nil)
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
                    program: program,
                    log: { log($0) }
                ),
                registry: .docker(server, package: package, program: program),
                engine: .docker(program),
                web: .network,
                host: .clever(application, folder: deploy, program: program, write: write, read: read),
                queue: .files(releases),
                pause: { duration in
                    do { try await clock.sleep(for: duration) } catch {}
                },
                log: { log($0) },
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
            do {
                let bytes = try File.System.Reading.system.bytes(at: path)
                return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
            } catch {
                return nil
            }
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
            var entries = (existing ?? "").split(separator: ":").compactMap { Path::Path(checking: Swift.String($0)) }
            let standard: [Path::Path] = ["/opt/homebrew/bin", "/usr/local/bin", home / (".local/bin" as Path::Path), "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            for directory in standard where !entries.contains(directory) {
                entries.append(directory)
            }
            return entries
        }

        public static func clone(of repository: IETF.RFC.`3986`.URI) -> Path::Path? {
            let segments = repository.path?.filter { !$0.isEmpty }
            guard let last = segments?.last else { return nil }
            let name = last.hasSuffix(".git") ? Swift.String(last.dropLast(4)) : last
            return Path::Path(checking: name)
        }

        public static func swift(_ version: Version.Semantic, home: Path::Path) -> Path::Path {
            let installed = home / ("Library/Developer/Toolchains" as Path::Path)
            guard let toolchain = installed.appended("swift-\(version)-RELEASE.xctoolchain") else { return "/usr/bin/swift" }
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
                    Updates this command first, but only when main of rule-codes/release moved from the commit it \
                    was built from, and then runs its new build. Makes the release clone exactly main and resolves \
                    afresh; after a fault it resolves once more on the packages it has, and fetches them all again \
                    only when that fails for a reason that is not the network. Stops as replaced when a newer release \
                    is queued or main has a newer head: before each resolution, after it, and before the push. Commits \
                    the resolution, takes the test result of main's head from census or else runs the tests once, \
                    builds the static Linux binary once, builds the image, checks it with the server's own requests, \
                    pushes it by digest and hands it to the Clever Cloud application. Once the application started \
                    the deployment, the resolution is pushed to main; then the release waits for the deployment and \
                    the health address. A failure names its cause: the host refused the image, started no deployment, \
                    stopped it, or runs it unhealthy. Nothing is put back after a deployment, because the new version \
                    may have migrated the database. Each line, with the seconds of each phase, is also written to one \
                    file in ~/Library/Logs/release, which the last line names. Needs docker running and logged in to \
                    the registry, and the Clever CLI logged in.

                    `dry-run` as the only argument runs the whole release up to the push and stops there, with exit \
                    code 0: nothing is pushed, deployed or recorded. A failure of the release ends the command with \
                    exit code 1.

                    `rollback` as the only argument hands the previous good image to the application again, \
                    which the last healthy release kept under the tag `previous`, and waits for it to run and \
                    answer healthy. It does not restore the database: after a release that migrated it, restore \
                    the backup taken before that release.
                    """
            )
        }

        public static var schema: Command::Command.Schema.Definition<Self> {
            Command::Command.Schema.Definition<Self> {}
        }

        public mutating func run() async throws(Command::Command.Error) {}
    }
#endif
