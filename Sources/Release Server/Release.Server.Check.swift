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

        func run(_ image: Swift.String, platform: Swift.String, name: Swift.String, _ machine: Release.Server.Machine) async throws(Release.Server.Failure) {
            let names = Names(name)
            let engine = machine.engine
            engine.remove([names.server, names.database], network: names.network)
            let failure = await failure(of: image, platform: platform, names, machine)
            engine.remove([names.server, names.database], network: names.network)
            if let failure { throw .unchecked(failure) }
        }

        private func failure(of image: Swift.String, platform: Swift.String, _ names: Names, _ machine: Release.Server.Machine) async -> Swift.String? {
            let engine = machine.engine
            do throws(Release.Server.Cause) {
                try engine.network(names.network)
            } catch {
                return "the check's network was not made:\n\(error.text)"
            }
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: names.database, image: Self.postgres, network: names.network, environment: ["POSTGRES_HOST_AUTH_METHOD": "trust"]))
            } catch {
                return "\(Self.postgres) did not start:\n\(error.text)"
            }
            let create = ["createdb", "--host", "127.0.0.1", "--username", "postgres", database]
            var created: Release.Server.Cause? = nil
            for attempt in 1...Self.creations {
                do throws(Release.Server.Cause) {
                    try engine.execute(create, in: names.database)
                    created = nil
                    break
                } catch {
                    created = error
                }
                if attempt < Self.creations { await machine.pause(.seconds(1)) }
            }
            if let created { return "the database \(database) was not created in \(Self.creations) tries:\n\(created.text)" }

            var variables = environment.filter { $0.key != "PORT" }
            variables[variable] = "postgres://postgres@\(names.database):5432/\(database)?sslmode=disable"
            variables["PORT"] = "\(port.value)"
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: names.server, image: image, network: names.network, platform: platform, environment: variables, port: port))
            } catch {
                return "the image did not start:\n\(error.text)"
            }
            func log() -> Swift.String {
                let lines = Release.Server.Check.trimmed(engine.log(of: names.server, lines: Self.lines))
                return lines.isEmpty ? "the server wrote nothing" : "the server's last lines:\n\(lines)"
            }
            let stopped = "the server stopped before \(health) answered"
            guard let address = engine.address(of: names.server, port: port) else {
                guard engine.running(names.server) else { return "\(stopped)\n\(log())" }
                return "the image does not answer on port \(port.value)\n\(log())"
            }

            func ask(_ request: Request) async -> Release.Server.Answer {
                await machine.web.ask(request.question(at: address))
            }
            var waits = 1
            while await ask(Request(path: health)).status?.code != 200 {
                guard engine.running(names.server) else { return "\(stopped)\n\(log())" }
                guard waits < Self.waits else { return "\(health) did not answer 200 in \(Self.waits) tries\n\(log())" }
                waits += 1
                await machine.pause(.seconds(1))
            }

            var wrong: [Swift.String] = []
            var requests = requests
            if let map {
                let listed = Self.addresses(in: await ask(Request(path: map)).body)
                if listed.isEmpty { wrong.append("\(map) names no address") }
                for path in listed where !requests.contains(where: { $0.path == path && $0.host == nil }) { requests.append(.init(path: path)) }
            }
            for request in requests {
                let answer = await ask(request)
                if answer.status?.code == request.status.code {
                    machine.log("check: \(request.name) answers \(answer.code)")
                } else {
                    wrong.append("\(request.name) answers \(answer.code), not \(request.status.code)")
                }
            }
            guard wrong.isEmpty else { return (wrong + [log()]).joined(separator: "\n") }
            return nil
        }

        package static func trimmed(_ text: Swift.String) -> Swift.String {
            Swift.String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
        }
    }
#endif
