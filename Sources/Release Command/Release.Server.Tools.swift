#if Command
    import Process
    import Process_Interface
    import Release_Server

    extension Release.Server {
        struct Tools: Sendable {
            let program: Process.Program
        }
    }

    extension Release.Server.Tools {
        static let waiting = "15"

        func run(_ arguments: [Swift.String]) throws(Release.Server.Cause) {
            let ran = program.run(arguments)
            guard ran.succeeded else { throw ran.cause }
        }

        func run(_ arguments: [Swift.String], at address: Release.Server.Database.Address) throws(Release.Server.Cause) {
            _ = try output(arguments, at: address, in: nil)
        }

        func ask(_ statement: Swift.String, at address: Release.Server.Database.Address, in database: Swift.String? = nil) throws(Release.Server.Cause) -> Swift.String {
            try output(
                ["psql", "--no-psqlrc", "--quiet", "--set", "ON_ERROR_STOP=1", "--no-align", "--tuples-only", "--command", statement],
                at: address,
                in: database
            )
        }

        func asking(_ statements: [Swift.String], at address: Release.Server.Database.Address, in database: Swift.String? = nil) throws(Release.Server.Cause) -> Swift.String {
            try output(
                ["sh", "-c", #"umask 077; exec "$@""#, "sh", "psql", "--no-psqlrc", "--quiet", "--set", "ON_ERROR_STOP=1", "--single-transaction"]
                    + statements.flatMap { ["--command", $0] },
                at: address,
                in: database
            )
        }

        private func output(
            _ arguments: [Swift.String],
            at address: Release.Server.Database.Address,
            in database: Swift.String?
        ) throws(Release.Server.Cause) -> Swift.String {
            let name = arguments.drop { ["sh", "-c"].contains($0) || $0.contains(" ") }.prefix(1).joined()
            var configuration = Process.Spawn.Configuration(
                executable: "/usr/bin/env",
                arguments: ["PATH=\(program.path.map(\.string).joined(separator: ":"))"] + arguments,
                stdout: .pipe,
                stderr: .pipe
            )
            for left in ["PGSERVICE", "PGSERVICEFILE", "PGHOSTADDR", "PGOPTIONS", "PGPASSFILE", "PGPASSWORD", "PGDATABASE"] { configuration.changes[left] = .some(nil) }
            for (setting, value) in address.settings { configuration.changes[setting] = Swift.Array(value.utf8) }
            if let database { configuration.changes["PGDATABASE"] = Swift.Array(database.utf8) }
            configuration.changes["PGCONNECT_TIMEOUT"] = Swift.Array(Self.waiting.utf8)
            let ran: Process.Output
            do throws(Process.Error) { ran = try program.running(configuration) } catch { throw .init("\(name) could not be started") }
            guard ran.succeeded else {
                let said = Release.Server.Cause.closed(address.withheld(from: ran.error))
                throw .init("\(name) failed: \(ran.exit)" + (said.isEmpty ? "" : "\n\(said)"))
            }
            return ran.output
        }
    }
#endif
