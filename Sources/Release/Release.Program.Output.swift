package import Process

extension Release.Program {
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

extension Release.Program.Output {
    package var succeeded: Swift.Bool { status == .exited(code: 0) }

    package var killed: Swift.Bool { status == .signaled(signal: 9) }

    package var signaled: Swift.Bool {
        if case .signaled = status { true } else { false }
    }

    package var exit: Swift.String {
        switch status {
        case .exited(let code): "exit status \(code)"
        case .signaled(let signal): "ended by signal \(signal)"
        case .stopped(let signal): "stopped by signal \(signal)"
        }
    }

    package var said: Swift.String {
        [error, output].map(Release.trimmed).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    package func tail(_ lines: Int = 15) -> Swift.String {
        (error + output).split(separator: "\n").suffix(lines).joined(separator: "\n")
    }
}
