#if Server
    public import File_System
    public import File_System_Interface
    import Path
    public import Process
    public import Process_Interface

    extension Release.Server {
        /// What a release runs with on one machine: the commands it starts, the files it looks at, how it waits, where
        /// it says what it did, and the machine's own places.
        public struct Driver: Sendable {
            /// Runs a program: the release starts every command through it.
            public let running: Process.Running

            /// Looks at the files of the machine; the release changes none through it.
            public let reading: File.System.Reading

            /// Waits the given number of seconds.
            public let pause: @Sendable (_ seconds: Int) async -> Void

            public let log: @Sendable (Swift.String) -> Void

            /// The home folder SwiftPM and git use; the build runs with only it and a fixed path in its environment.
            /// The deployment folder is under it.
            public let home: Swift.String

            /// The clone the release builds in; it is never a working checkout.
            public let clone: Swift.String

            /// The `swift` executable of the release's toolchain.
            public let swift: Swift.String

            public let path: Swift.String?

            public init(
                running: Process.Running,
                reading: File.System.Reading,
                pause: @escaping @Sendable (_ seconds: Int) async -> Void,
                log: @escaping @Sendable (Swift.String) -> Void,
                home: Swift.String,
                clone: Swift.String,
                swift: Swift.String,
                path: Swift.String? = nil
            ) {
                self.running = running
                self.reading = reading
                self.pause = pause
                self.log = log
                self.home = home
                self.clone = clone
                self.swift = swift
                self.path = path
            }
        }
    }

    extension Release.Server.Driver {
        /// Runs a command through `/usr/bin/env`, so its name is looked up on the path, in a directory or the current
        /// one, capturing what it writes. A command that cannot start answers with status 127 and the reason.
        package func run(_ arguments: [Swift.String], _ directory: Swift.String?) -> Release.Server.Output {
            let name = arguments.first ?? ""
            var working: Path::Path?
            if let directory {
                do throws(Path::Path.Error) {
                    working = try Path::Path(validating: directory)
                } catch {
                    return .init(status: 127, output: "", error: "\(name): \(error)")
                }
            }
            let envArguments =
                if let path, !path.isEmpty, arguments.first != "env" {
                    ["PATH=\(path)"] + arguments
                } else {
                    arguments
                }
            let configuration = Process.Spawn.Configuration(
                executable: "/usr/bin/env",
                arguments: envArguments,
                stdout: .pipe,
                stderr: .pipe,
                directory: working
            )
            let output: Process.Output
            do throws(Process.Error) {
                output = try running(configuration)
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

        /// Whether a file or folder is at a path.
        package func exists(_ path: Swift.String) -> Bool {
            do throws(Path::Path.Error) {
                return reading.exists(at: try File.Path(validating: path))
            } catch {
                return false
            }
        }

        /// A text file's contents, or nil when it cannot be read.
        package func read(_ path: Swift.String) -> Swift.String? {
            do {
                let bytes = try reading.bytes(at: try File.Path(validating: path))
                return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
            } catch {
                return nil
            }
        }
    }
#endif
