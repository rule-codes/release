#if Server
    public import File_System
    public import File_System_Interface
    import Path
    public import Process
    public import Process_Interface

    extension Release.Server {
        public struct Driver: Sendable {
            public let running: Process.Running

            public let reading: File.System.Reading

            public let pause: @Sendable (_ seconds: Int) async -> Void

            public let log: @Sendable (Swift.String) -> Void

            public let home: Swift.String

            public let clone: Swift.String

            public let swift: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the PATH variable handed to each child: folders joined by colons, as the shell writes it; not one path on this machine.
            public let path: Swift.String?

            public let testing: [Swift.String]

            public let elapsed: @Sendable () -> Swift.Duration

            public init(
                running: Process.Running,
                reading: File.System.Reading,
                pause: @escaping @Sendable (_ seconds: Int) async -> Void,
                log: @escaping @Sendable (Swift.String) -> Void,
                home: Swift.String,
                clone: Swift.String,
                swift: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: the PATH variable handed to each child: folders joined by colons, as the shell writes it; not one path on this machine.
                path: Swift.String? = nil,
                testing: [Swift.String] = [],
                elapsed: @escaping @Sendable () -> Swift.Duration = { .zero }
            ) {
                self.running = running
                self.reading = reading
                self.pause = pause
                self.log = log
                self.home = home
                self.clone = clone
                self.swift = swift
                self.path = path
                self.testing = testing
                self.elapsed = elapsed
            }
        }
    }

    extension Release.Server.Driver {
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

        package func exists(_ path: Swift.String) -> Bool {
            do throws(Path::Path.Error) {
                return reading.exists(at: try File.Path(validating: path))
            } catch {
                return false
            }
        }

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
