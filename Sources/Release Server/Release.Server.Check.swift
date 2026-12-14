#if Server
    public import IETF_RFC_3986
    internal import IETF_RFC_9110

    extension Release.Server {
        public struct Check: Sendable, Equatable {
            public let database: Swift.String

            public let variable: Swift.String

            public let environment: [Swift.String: Swift.String]

            public let port: IETF.RFC.`3986`.URI.Port

            // swift-linter:disable:next raw concept
            // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            public let health: Swift.String

            public let requests: [Request]

            // swift-linter:disable:next raw concept
            // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            public let map: Swift.String?

            public init(
                database: Swift.String,
                variable: Swift.String,
                environment: [Swift.String: Swift.String] = [:],
                port: IETF.RFC.`3986`.URI.Port = .init(8080),
                // swift-linter:disable:next raw concept
                // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
                health: Swift.String = "/health",
                requests: [Request],
                // swift-linter:disable:next raw concept
                // REASON: the path of a request as it is written after the address, handed to curl as written; not a folder on this machine.
                map: Swift.String? = nil
            ) {
                self.database = database
                self.variable = variable
                self.environment = environment
                self.port = port
                self.health = health
                self.requests = requests
                self.map = map
            }
        }
    }

    extension Release.Server.Check {
        static func addresses(in sitemap: Swift.String) -> [Swift.String] {
            sitemap.split(separator: "<loc>", omittingEmptySubsequences: false).dropFirst().compactMap { piece in
                guard let end = piece.firstRange(of: "</loc>") else { return nil }
                let address = piece[..<end.lowerBound]
                guard let scheme = address.firstRange(of: "://") else { return Swift.String(address) }
                let rest = address[scheme.upperBound...]
                return rest.firstIndex(of: "/").map { Swift.String(rest[$0...]) } ?? "/"
            }
        }
    }

    extension Release.Server.Check {
        public static let postgres = "postgres:18"

        public static let creations = 60
        public static let waits = 120

        static let lines = 40

        func run(_ image: Swift.String, platform: Swift.String, name: Swift.String, _ driver: Release.Server.Driver) async throws(Release.Server.Failure) {
            let names = Names(name)
            func remove() {
                _ = driver.run(["docker", "rm", "--force", "--volumes", names.server, names.database], nil)
                _ = driver.run(["docker", "network", "rm", names.network], nil)
            }
            remove()
            let failure = await failure(of: image, platform: platform, names, driver)
            remove()
            if let failure { throw .unchecked(failure) }
        }

        private func failure(of image: Swift.String, platform: Swift.String, _ names: Names, _ driver: Release.Server.Driver) async -> Swift.String? {
            func docker(_ arguments: [Swift.String]) -> Release.Server.Output { driver.run(["docker"] + arguments, nil) }
            func said(_ output: Release.Server.Output) -> Swift.String { Release.Server.trimmed(output.error + output.output) }

            let network = docker(["network", "create", names.network])
            guard network.status == 0 else { return "the check's network was not made:\n\(said(network))" }
            let postgres = docker(["run", "--detach", "--name", names.database, "--network", names.network, "--env", "POSTGRES_HOST_AUTH_METHOD=trust", Self.postgres])
            guard postgres.status == 0 else { return "\(Self.postgres) did not start:\n\(said(postgres))" }
            let create = ["exec", names.database, "createdb", "--host", "127.0.0.1", "--username", "postgres", database]
            var created = docker(create)
            var tries = 1
            while created.status != 0, tries < Self.creations {
                tries += 1
                await driver.pause(1)
                created = docker(create)
            }
            guard created.status == 0 else { return "the database \(database) was not created in \(Self.creations) tries:\n\(said(created))" }

            var start = ["run", "--detach", "--name", names.server, "--network", names.network, "--platform", platform, "--publish", "127.0.0.1::\(port.value)"]
            start += ["--env", "\(variable)=postgres://postgres@\(names.database):5432/\(database)?sslmode=disable"]
            start += ["--env", "PORT=\(port.value)"]
            for (name, value) in environment.sorted(by: { $0.key < $1.key }) where name != "PORT" { start += ["--env", "\(name)=\(value)"] }
            let started = docker(start + [image])
            guard started.status == 0 else { return "the image did not start:\n\(said(started))" }
            func log() -> Swift.String {
                let lines = said(docker(["logs", "--tail", "\(Self.lines)", names.server]))
                return lines.isEmpty ? "the server wrote nothing" : "the server's last lines:\n\(lines)"
            }
            func running() -> Bool { Release.Server.trimmed(docker(["inspect", "--format", "{{.State.Running}}", names.server]).output) == "true" }
            let stopped = "the server stopped before \(health) answered"
            let published = docker(["port", names.server, "\(port.value)/tcp"])
            guard let address = published.output.split(separator: "\n").first.map({ Release.Server.trimmed(Swift.String($0)) }), !address.isEmpty else {
                guard running() else { return "\(stopped)\n\(log())" }
                return "the image does not answer on port \(port.value):\n\(said(published))\n\(log())"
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
            var requests = requests
            if let map {
                let listed = Self.addresses(in: driver.run(["curl", "--silent", "--max-time", "30", "http://\(address)\(map)"], nil).output)
                if listed.isEmpty { wrong.append("\(map) names no address") }
                for path in listed where !requests.contains(where: { $0.path == path && $0.host == nil }) { requests.append(.init(path: path)) }
            }
            for request in requests {
                let asked = driver.run(["curl", "--silent", "--output", "/dev/null", "--write-out", "%{http_code}", "--max-time", "30"] + request.arguments(at: address), nil)
                let status = Release.Server.trimmed(asked.output)
                if status == "\(request.status.code)" {
                    driver.log("check: \(request.name) answers \(status)")
                } else {
                    wrong.append("\(request.name) answers \(status.isEmpty ? "000" : status), not \(request.status.code)")
                }
            }
            guard wrong.isEmpty else { return (wrong + [log()]).joined(separator: "\n") }
            return nil
        }
    }
#endif
