#if Server
    internal import Path
    package import Process
    package import Process_Interface

    extension Release.Server {
        package struct Program: Sendable {
            package let running: Process.Running

            // swift-linter:disable:next raw concept
            // REASON: the PATH variable handed to each child: folders joined by colons, as the shell writes it.
            package let path: Swift.String

            package init(
                running: Process.Running,
                // swift-linter:disable:next raw concept
                // REASON: the PATH variable handed to each child: folders joined by colons, as the shell writes it.
                path: Swift.String
            ) {
                self.running = running
                self.path = path
            }

            package struct Output: Sendable, Equatable {
                package let status: Int32
                package let output: Swift.String
                package let error: Swift.String

                package init(status: Int32, output: Swift.String, error: Swift.String) {
                    self.status = status
                    self.output = output
                    self.error = error
                }

                package var succeeded: Swift.Bool { status == 0 }

                package var said: Swift.String {
                    [error, output].map(Release.Server.Check.trimmed).filter { !$0.isEmpty }.joined(separator: "\n")
                }

                package var cause: Release.Server.Cause { .init(said.isEmpty ? "exit status \(status)" : "\(said)\nexit status \(status)") }
            }
        }
    }

    extension Release.Server.Program {
        // swift-linter:disable:next raw concept
        // REASON: a folder on this machine as the release values and the machine name it, validated as a Path here.
        package func run(_ arguments: [Swift.String], in directory: Swift.String? = nil, streamed: Swift.Bool = false) -> Output {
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
                arguments: ["PATH=\(path)"] + arguments,
                stdout: streamed ? .inherit : .pipe,
                stderr: streamed ? .inherit : .pipe,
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
    }
#endif
