#if Command
    public import Command
    public import Release_Server
    import Environment
    import File_System
    import Path
    import Process

    extension Release.Server {
        /// A server's release command: the executable a server releases itself with calls `main(arguments:_:)`
        /// with its `Release.Server`, and nothing else. It reads the arguments, finds the machine's places, runs the
        /// release with the live driver, and says why when it stopped.
        ///
        /// The machine's places come from its home folder: the clone is `Library/Caches/<product>` under it, and
        /// `swift` is the installed swift.org toolchain of the release's Swift version when there is one, else
        /// `/usr/bin/swift`.
        public struct Command: Sendable, Equatable {
            public init() {}
        }
    }

    extension Release.Server.Command {
        /// Reads the command line, releases the server, and ends the process: with 0 when the release is healthy,
        /// 0 after printing the help it was asked for, the arguments' own code when they could not be read, and 1
        /// when the release stopped, after printing why and what it left behind.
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
                print("error: " + reason(error))
                Process.Exit.normal(1)
            }
        }

        /// The arguments read, or the reason they cannot be.
        public static func parse(_ arguments: [Swift.String]) throws(Command::Command.Error) -> Self {
            try Command::Command.parse(Self.self, from: arguments, initial: Self())
        }

        /// The help a command prints when asked with `--help`.
        public static var help: Swift.String {
            var text = ""
            Command::Command.Help<Self>().serialize(schema, into: &text)
            return text
        }

        /// The live driver for a server's release on this machine, with `home` as its home folder, waiting on the
        /// continuous clock.
        public static func driver(for server: Release.Server, home: Swift.String) -> Release.Server.Driver {
            driver(for: server, home: home, clock: _Concurrency.ContinuousClock())
        }

        /// The live driver for a server's release on this machine, with `home` as its home folder, waiting on
        /// `clock`.
        public static func driver<Waiting: _Concurrency.Clock & Sendable>(
            for server: Release.Server,
            home: Swift.String,
            clock: Waiting
        ) -> Release.Server.Driver where Waiting.Duration == Swift.Duration {
            Release.Server.Driver(
                run: Release.Server.Command.run,
                exists: Release.Server.Command.exists,
                read: Release.Server.Command.read,
                pause: { seconds in
                    // swift-linter:disable:next try optional
                    // REASON: a clock's sleep throws untyped, and a cancelled wait only ends the pause early; the release then asks Clever again.
                    // swiftlint:disable:next no_try_optional
                    try? await clock.sleep(for: .seconds(seconds))
                },
                log: { print($0) },
                home: home,
                clone: "\(home)/Library/Caches/\(clone(of: server.repository))",
                swift: swift(server.toolchain.version, home: home)
            )
        }

        /// The folder name of a repository's release clone: the repository's own name, as `git clone` would give it.
        /// Not the product's name: a product in a folder of its repository is usually named as that folder, and a
        /// clone with the same name makes SwiftPM take the repository's root package for the product's own.
        public static func clone(of repository: Swift.String) -> Swift.String {
            var name = repository[...]
            while name.hasSuffix("/") { name = name.dropLast() }
            if let slash = name.lastIndex(of: "/") { name = name[name.index(after: slash)...] }
            if name.hasSuffix(".git") { name = name.dropLast(4) }
            return Swift.String(name)
        }

        /// The installed swift.org toolchain's `swift` for a Swift version, else `/usr/bin/swift`.
        public static func swift(_ version: Swift.String, home: Swift.String) -> Swift.String {
            let installed = "\(home)/Library/Developer/Toolchains/swift-\(version)-RELEASE.xctoolchain/usr/bin/swift"
            return exists(installed) ? installed : "/usr/bin/swift"
        }

        /// Why a release stopped, and what it left behind, in words.
        public static func reason(_ failure: Release.Server.Failure) -> Swift.String {
            switch failure {
            case .unfetched(let why): "the release clone could not reach main; nothing was built:\n\(why)"

            case .unresolved(let why): "the dependencies did not resolve; nothing was built:\n\(why)"

            case .unbuilt(let why): "the binary or the image did not build; nothing was pushed:\n\(why)"

            case .unchecked(let why): "the image failed its check; nothing was pushed:\n\(why)"

            case .unpushed(let why): "the image was not pushed; nothing was deployed:\n\(why)"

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
                    binary and the image, checks the image with the server's own requests, pushes it by digest, \
                    deploys that digest and waits for the health address. Only a healthy release pushes its \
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

        /// Reading the arguments is all the command does; `main(arguments:_:)` runs the release with its server.
        public mutating func run() async throws(Command::Command.Error) {}
    }
    extension Release.Server.Command {
        /// Runs a command through `/usr/bin/env`, so its name is looked up on the path, capturing what it writes.
        @Sendable static func run(_ arguments: [Swift.String], _ directory: Swift.String?) -> Release.Server.Output {
            let name = arguments.first ?? ""
            var working: Path::Path?
            if let directory {
                do throws(Path::Path.Error) {
                    working = try Path::Path(validating: directory)
                } catch {
                    return .init(status: 127, output: "", error: "\(name): \(error)")
                }
            }
            let configuration = Process.Spawn.Configuration(
                executable: "/usr/bin/env",
                arguments: arguments,
                stdout: .pipe,
                stderr: .pipe,
                directory: working
            )
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(configuration)
            } catch {
                return .init(status: 127, output: "", error: "\(name): \(error)")
            }
            let status: Int32 =
                switch output.status {
                case .exited(let code): code
                case .signaled(let signal), .stopped(let signal): 128 + signal
                }
            return .init(
                status: status,
                output: Swift.String(decoding: output.stdout ?? [], as: UTF8.self),
                error: Swift.String(decoding: output.stderr ?? [], as: UTF8.self)
            )
        }

        @Sendable static func exists(_ path: Swift.String) -> Bool {
            do throws(Path::Path.Error) {
                return File.System.Stat.exists(at: try File.Path(validating: path))
            } catch {
                return false
            }
        }

        @Sendable static func read(_ path: Swift.String) -> Swift.String? {
            do {
                let bytes = try File(try File.Path(validating: path)).read.bytes()
                return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
            } catch {
                return nil
            }
        }
    }
#endif
