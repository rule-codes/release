#if Server
    package import Process
    package import Process_Interface

    extension Release.Server {
        package struct Program: Sendable {
            package let running: Process.Running

            package let path: [Path::Path]

            package init(running: Process.Running, path: [Path::Path]) {
                self.running = running
                self.path = path
            }
        }
    }

    extension Release.Server.Program {
        package func run(_ arguments: [Swift.String], in directory: Path::Path? = nil, streams: Streams = .captured) -> Output {
            let name = arguments.first ?? ""
            let configuration = Process.Spawn.Configuration(
                executable: "/usr/bin/env",
                arguments: ["PATH=\(path.map(\.string).joined(separator: ":"))"] + arguments,
                stdout: streams == .inherited ? .inherit : .pipe,
                stderr: streams == .inherited ? .inherit : .pipe,
                directory: directory
            )
            let output: Process.Output
            do throws(Process.Error) {
                output = try running(configuration)
            } catch {
                return .init(status: .exited(code: 127), output: "", error: "\(name): \(error)")
            }
            return .init(
                status: output.status,
                output: Swift.String(decoding: output.stdout ?? [], as: UTF8.self),
                error: Swift.String(decoding: output.stderr ?? [], as: UTF8.self)
            )
        }
    }
#endif
