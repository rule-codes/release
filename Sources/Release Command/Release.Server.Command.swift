#if Command
    public import Command
    public import Release_Server
    import Environment
    import File_System
    import File_System_Interface
    import Path
    import Process
    import Process_Interface

    extension Release.Server {
        public struct Command: Sendable, Equatable {
            public init() {}
        }
    }

    extension Release.Server.Command {
        public static func main(arguments: [Swift.String]? = nil, _ server: Release.Server) async -> Never {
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
                print("error: HOME is not set, and the release clone and the deployment folder are under it")
                Process.Exit.normal(1)
            }
            do throws(Release.Server.Failure) {
                _ = try await server.run(driver(for: server, home: home))
                Process.Exit.normal(0)
            } catch {
                if case .replaced = error {
                    print("not released: " + reason(error))
                    Process.Exit.normal(0)
                }
                print("error: " + reason(error))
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

        public static func driver(for server: Release.Server, home: Swift.String) -> Release.Server.Driver {
            driver(for: server, home: home, clock: _Concurrency.ContinuousClock())
        }

        public static func driver<Waiting: _Concurrency.Clock & Sendable>(
            for server: Release.Server,
            home: Swift.String,
            clock: Waiting
        ) -> Release.Server.Driver where Waiting.Duration == Swift.Duration {
            let began = clock.now
            return Release.Server.Driver(
                running: .spawn,
                reading: .system,
                pause: { seconds in
                    // swift-linter:disable:next try optional
                    // REASON: a clock's sleep throws untyped, and a cancelled wait only ends the pause early; the release then asks Clever again.
                    try? await clock.sleep(for: .seconds(seconds))
                },
                log: { print($0) },
                home: home,
                clone: "\(home)/Library/Caches/\(clone(of: server.repository))",
                swift: swift(server.toolchain.version, home: home),
                path: path(existing: Environment.read("PATH"), home: home),
                testing: testing { Environment.read($0) },
                elapsed: { began.duration(to: clock.now) }
            )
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
            for directory in ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"] {
                if !entries.contains(directory) {
                    entries.append(directory)
                }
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
            return exists(installed) ? installed : "/usr/bin/swift"
        }

        public static func reason(_ failure: Release.Server.Failure) -> Swift.String {
            switch failure {
            case .unfetched(let why): "the release clone could not reach main; nothing was built:\n\(why)"

            case .unresolved(let why): "the dependencies did not resolve; nothing was built:\n\(why)"

            case .untested(let why): "the product's tests failed or did not build on the resolved pins; no image was built:\n\(why)"

            case .unbuilt(let why): "the binary or the image did not build; nothing was pushed:\n\(why)"

            case .unchecked(let why): "the image failed its check; nothing was pushed:\n\(why)"

            case .unpushed(let why): "the image was not pushed; nothing was deployed:\n\(why)"

            case .replaced(let newer):
                "a newer release of this product replaces this one, and nothing was built: \(newer)"

            case .unhealthy(let image, let previous):
                "the release failed its health check; \(image) stays deployed and nothing was put back. The way back is the database backup taken before this release, with the image before it: \(previous ?? "nothing")"
            }
        }
    }

    extension Release.Server.Command: Command::Command.`Protocol` {
        public static var configuration: Command::Command.Configuration {
            Command::Command.Configuration(
                name: "release",
                abstract: "Release this server: the latest main with the latest main of every dependency, deployed and healthy.",
                discussion: """
                    Resolves afresh in the server's release clone and commits the resolution, builds the static Linux \
                    binary once, takes the test result of main's head from census or else runs the package's tests once after the build, builds the image, checks the image with the server's own requests, pushes it by digest, \
                    deploys that digest and waits for the health address. Of the releases of one product queued on this \
                    machine only the newest runs: one that a newer release follows in the queue, or that finds a newer \
                    head on main before it builds, ends without building and names the release that replaces it. Only a healthy release pushes its \
                    resolution to main. A release that fails after deploying stays deployed: nothing is put back, \
                    because the new version has already migrated the database. Needs docker running, docker logged \
                    in to the registry, and clever logged in. The check starts the image beside a throwaway \
                    postgres:18, with the server's variable set to \
                    postgres://postgres@<host>:5432/<database>?sslmode=disable, PORT set to the server's port, and \
                    the rest of the server's environment.
                    """
            )
        }

        public static var schema: Command::Command.Schema.Definition<Self> {
            Command::Command.Schema.Definition<Self> {}
        }

        public mutating func run() async throws(Command::Command.Error) {}
    }
    extension Release.Server.Command {
        static func exists(_ path: Swift.String) -> Bool {
            do throws(Path::Path.Error) {
                return File.System.Stat.exists(at: try File.Path(validating: path))
            } catch {
                return false
            }
        }
    }
#endif
