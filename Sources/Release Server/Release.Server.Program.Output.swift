#if Server
    package import Process

    extension Release.Server.Program {
        package struct Output: Sendable, Equatable {
            package let status: Process.Status
            package let output: Swift.String
            package let error: Swift.String

            package init(status: Process.Status, output: Swift.String, error: Swift.String) {
                self.status = status
                self.output = output
                self.error = error
            }
        }
    }

    extension Release.Server.Program.Output {
        package var succeeded: Swift.Bool { status == .exited(code: 0) }

        package var killed: Swift.Bool { status == .signaled(signal: 9) }

        package var exit: Swift.String {
            switch status {
            case .exited(let code): "exit status \(code)"
            case .signaled(let signal): "ended by signal \(signal)"
            case .stopped(let signal): "stopped by signal \(signal)"
            }
        }

        package var said: Swift.String {
            [error, output].map(Release.Server.Check.trimmed).filter { !$0.isEmpty }.joined(separator: "\n")
        }

        package var cause: Release.Server.Cause { .init(said.isEmpty ? exit : "\(said)\n\(exit)") }
    }
#endif
