extension Release.Server {
    /// The check of a server's image before it is pushed, as the values one server gives.
    ///
    /// The check starts a throwaway PostgreSQL with one database, starts the image beside it with the database's
    /// address in its environment, waits for the image's health path, asks every request and compares its status
    /// with the one expected, and removes all it started, whatever happened. It runs the image itself because a page
    /// that needs more stack than a thread has ends the whole server, and the static Linux binary gives a thread far
    /// less than a Mac does, so no run on a Mac shows it.
    ///
    /// The steps are the same for every server and are this package's; these values are the server's own.
    public struct Check: Sendable, Equatable {
        /// The name of the one database the throwaway PostgreSQL gets.
        public let database: Swift.String

        /// The name of the environment variable the image reads the database's address from. The address is
        /// `postgres://postgres@<host>:5432/<database>?sslmode=disable`, on a PostgreSQL that trusts every
        /// connection. The query is part of the fixed format, not a value: the check's PostgreSQL has no TLS, so
        /// `disable` is the one mode that is true of it, and a server cannot give another that would connect.
        public let variable: Swift.String

        /// The rest of the environment the image starts with, by name. `PORT` is not taken from here: the check gives
        /// it from `port`.
        public let environment: [Swift.String: Swift.String]

        /// The port the server listens on inside the image, given to it as `PORT`.
        public let port: Int

        // swift-linter:disable:next raw concept
        // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
        /// The path that answers 200 once the server is ready.
        public let health: Swift.String

        /// The requests the image must answer, each with the status expected.
        public let requests: [Request]

        public init(
            database: Swift.String,
            variable: Swift.String,
            environment: [Swift.String: Swift.String] = [:],
            port: Int = 8080,
            // swift-linter:disable:next raw concept
            // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            health: Swift.String = "/health",
            requests: [Request]
        ) {
            self.database = database
            self.variable = variable
            self.environment = environment
            self.port = port
            self.health = health
            self.requests = requests
        }
    }
}

extension Release.Server.Check {
    /// The PostgreSQL image the check starts.
    public static let postgres = "postgres:18"

    /// How many times, a second apart, the check tries to create the database, and how many times it asks the health
    /// path before it calls the image failed.
    public static let creations = 60
    public static let waits = 120

    /// How many of the server's last lines a failed check reports.
    static let lines = 40

    /// Checks an image, named so that two checks on one machine do not meet, and removes everything the check
    /// started, whatever happened.
    func run(_ image: Swift.String, platform: Swift.String, name: Swift.String, _ driver: Release.Server.Driver) async throws(Release.Server.Failure) {
        let names = Names(name)
        func remove() {
            _ = driver.run(["docker", "rm", "--force", "--volumes", names.server, names.database], nil)
            _ = driver.run(["docker", "network", "rm", names.network], nil)
        }
        // WHY: a check that was killed leaves its containers behind, and their names would refuse this one.
        remove()
        let failure = await failure(of: image, platform: platform, names, driver)
        remove()
        if let failure { throw .unchecked(failure) }
    }

    /// Why the image fails the check, or nil when it passes. It removes nothing.
    private func failure(of image: Swift.String, platform: Swift.String, _ names: Names, _ driver: Release.Server.Driver) async -> Swift.String? {
        func docker(_ arguments: [Swift.String]) -> Release.Server.Output { driver.run(["docker"] + arguments, nil) }
        func said(_ output: Release.Server.Output) -> Swift.String { Release.Server.trimmed(output.error + output.output) }

        let network = docker(["network", "create", names.network])
        guard network.status == 0 else { return "the check's network was not made:\n\(said(network))" }
        let postgres = docker(["run", "--detach", "--name", names.database, "--network", names.network, "--env", "POSTGRES_HOST_AUTH_METHOD=trust", Self.postgres])
        guard postgres.status == 0 else { return "\(Self.postgres) did not start:\n\(said(postgres))" }
        // WHY: while PostgreSQL sets itself up it answers only on its socket and then restarts; asking over TCP
        // succeeds only on the server that stays.
        let create = ["exec", names.database, "createdb", "--host", "127.0.0.1", "--username", "postgres", database]
        var created = docker(create)
        var tries = 1
        while created.status != 0, tries < Self.creations {
            tries += 1
            await driver.pause(1)
            created = docker(create)
        }
        guard created.status == 0 else { return "the database \(database) was not created in \(Self.creations) tries:\n\(said(created))" }

        var start = ["run", "--detach", "--name", names.server, "--network", names.network, "--platform", platform, "--publish", "127.0.0.1::\(port)"]
        start += ["--env", "\(variable)=postgres://postgres@\(names.database):5432/\(database)?sslmode=disable"]
        start += ["--env", "PORT=\(port)"]
        // WHY: the port is published and asked as `port`; a PORT from the environment would make the server listen
        // where the check does not ask.
        for (name, value) in environment.sorted(by: { $0.key < $1.key }) where name != "PORT" { start += ["--env", "\(name)=\(value)"] }
        let started = docker(start + [image])
        guard started.status == 0 else { return "the image did not start:\n\(said(started))" }
        func log() -> Swift.String {
            let lines = said(docker(["logs", "--tail", "\(Self.lines)", names.server]))
            return lines.isEmpty ? "the server wrote nothing" : "the server's last lines:\n\(lines)"
        }
        func running() -> Bool { Release.Server.trimmed(docker(["inspect", "--format", "{{.State.Running}}", names.server]).output) == "true" }
        let stopped = "the server stopped before \(health) answered"
        let published = docker(["port", names.server, "\(port)/tcp"])
        guard let address = published.output.split(separator: "\n").first.map({ Release.Server.trimmed(Swift.String($0)) }), !address.isEmpty else {
            // WHY: a container that has stopped has no published port, so a server that stops at once is told
            // apart from one that was not published.
            guard running() else { return "\(stopped)\n\(log())" }
            return "the image does not answer on port \(port):\n\(said(published))\n\(log())"
        }

        func healthy() -> Bool {
            driver.run(["curl", "--fail", "--silent", "--output", "/dev/null", "--max-time", "5", "http://\(address)\(health)"], nil).status == 0
        }
        var waits = 1
        while !healthy() {
            guard running() else { return "\(stopped)\n\(log())" }
            guard waits < Self.waits else { return "\(health) did not answer 200 in \(Self.waits) tries\n\(log())" }
            waits += 1
            await driver.pause(1)
        }

        var wrong: [Swift.String] = []
        for request in requests {
            let asked = driver.run(["curl", "--silent", "--output", "/dev/null", "--write-out", "%{http_code}", "--max-time", "30"] + request.arguments(at: address), nil)
            // WHY: curl prints 000 when the server gave no answer at all, as when the request ended it.
            let status = Release.Server.trimmed(asked.output)
            if status == "\(request.status)" {
                driver.log("check: \(request.name) answers \(status)")
            } else {
                wrong.append("\(request.name) answers \(status.isEmpty ? "000" : status), not \(request.status)")
            }
        }
        guard wrong.isEmpty else { return (wrong + [log()]).joined(separator: "\n") }
        return nil
    }
}

extension Release.Server.Check {
    /// What one check names in Docker: its network, its PostgreSQL and the server it starts.
    struct Names: Sendable, Equatable {
        let network: Swift.String
        let database: Swift.String
        let server: Swift.String

        /// Names from the product and commit of a release; Docker takes only letters, digits, `_`, `.` and `-`.
        init(_ name: Swift.String) {
            let base = "check-" + Swift.String(name.map { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) ? $0 : "-" })
            self.network = base
            self.database = base + "-database"
            self.server = base + "-server"
        }
    }
}
