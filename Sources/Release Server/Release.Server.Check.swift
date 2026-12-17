#if Server
    extension Release.Server {
        public struct Check: Sendable, Equatable {
            public let database: ISO.`9075`.Identifier

            public let variable: Environment.Name

            public let environment: [Environment.Name: Swift.String]

            public let port: IETF.RFC.`3986`.URI.Port

            public let health: IETF.RFC.`3986`.URI.Path

            public let requests: [Request]

            public let map: IETF.RFC.`3986`.URI.Path?

            public init(
                database: ISO.`9075`.Identifier,
                variable: Environment.Name,
                environment: [Environment.Name: Swift.String] = [:],
                port: IETF.RFC.`3986`.URI.Port = .init(8080),
                health: IETF.RFC.`3986`.URI.Path = ["health"],
                requests: [Request],
                map: IETF.RFC.`3986`.URI.Path? = nil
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
        static func addresses(in sitemap: Swift.String) -> [IETF.RFC.`3986`.URI.Path] {
            sitemap.split(separator: "<loc>", omittingEmptySubsequences: false).dropFirst().compactMap { piece in
                guard let end = piece.firstRange(of: "</loc>") else { return nil }
                guard let address = try? IETF.RFC.`3986`.URI(piece[..<end.lowerBound]) else { return nil }
                return address.path ?? []
            }
        }
    }

    extension Release.Server.Check {
        public static func postgres() throws(OCI.Distribution.Reference.Error) -> OCI.Distribution.Reference {
            try .init("postgres:18")
        }

        public static let creations: Cardinal = 60
        public static let waits: Cardinal = 120

        static let lines: Cardinal = 40

        func run(
            _ image: OCI.Distribution.Reference,
            platform: OCI.Image.Platform,
            name: Swift.String,
            _ machine: Release.Server.Machine
        ) async throws(Release.Server.Failure) {
            let names: Names
            do throws(Release.Server.Engine.Name.Error) { names = try Names(name) } catch { throw .unchecked("the check's names are not ones Docker takes: \(error)") }
            let engine = machine.engine
            engine.remove([names.server, names.database], network: names.network)
            var failure = await serve(names, machine)
            if failure == nil { failure = await self.failure(of: image, platform: platform, names, machine) }
            engine.remove([names.server, names.database], network: names.network)
            if let failure { throw .unchecked(failure) }
        }

        func run(
            _ image: OCI.Distribution.Reference,
            platform: OCI.Image.Platform,
            served names: Names,
            _ machine: Release.Server.Machine
        ) async throws(Release.Server.Failure) {
            if let failure = await failure(of: image, platform: platform, names, machine) { throw .unchecked(failure) }
        }

        static let tests = ISO.`9075`.Identifier("test")

        static let password = "postgres"

        static let published: IETF.RFC.`3986`.URI.Port = 5432

        func serve(_ names: Names, _ machine: Release.Server.Machine) async -> Swift.String? {
            let engine = machine.engine
            do throws(Release.Server.Cause) {
                try engine.network(names.network)
            } catch {
                return "the network of the database server was not made:\n\(error.text)"
            }
            let postgres: OCI.Distribution.Reference
            do throws(OCI.Distribution.Reference.Error) {
                postgres = try Self.postgres()
            } catch {
                return "the database server's image is not valid: \(error)"
            }
            let environment: [Environment.Name: Swift.String]
            do throws(Environment.Name.Error) {
                environment = [try Environment.Name("POSTGRES_HOST_AUTH_METHOD"): "trust", try Environment.Name("POSTGRES_PASSWORD"): Self.password]
            } catch {
                return "the database server's own values are not valid: \(error)"
            }
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: names.database, image: postgres, network: names.network, environment: environment, port: Self.published))
            } catch {
                return "\(postgres) did not start:\n\(error.text)"
            }
            var created: Release.Server.Cause? = nil
            var attempt: Cardinal = 1
            while true {
                do throws(Release.Server.Cause) {
                    try engine.execute(Self.create(database), in: names.database)
                    created = nil
                    break
                } catch {
                    created = error
                }
                guard attempt < Self.creations else { break }
                attempt += .one
                await machine.pause(.seconds(1))
            }
            if let created { return "the database \(database.name) was not created in \(Self.creations) tries:\n\(created.text)" }
            do throws(Release.Server.Cause) {
                try engine.execute(Self.create(Self.tests), in: names.database)
            } catch {
                return "the database \(Self.tests.name) for the tests was not created:\n\(error.text)"
            }
            return nil
        }

        static func create(_ database: ISO.`9075`.Identifier) -> [Swift.String] {
            ["createdb", "--host", "127.0.0.1", "--username", "postgres", database.name]
        }

        func testing(_ names: Names, _ machine: Release.Server.Machine) -> [Environment.Name: Swift.String]? {
            guard let address = machine.engine.address(of: names.database, port: Self.published), let port = address.port else { return nil }
            let values: [(Swift.String, Swift.String)] = [
                ("POSTGRES_HOST", "127.0.0.1"), ("POSTGRES_PORT", "\(port)"), ("POSTGRES_USER", "postgres"),
                ("POSTGRES_PASSWORD", Self.password), ("POSTGRES_DB", Self.tests.name),
            ]
            var environment: [Environment.Name: Swift.String] = [:]
            for (text, value) in values {
                guard let name = Environment.Name(rawValue: text) else { return nil }
                environment[name] = value
            }
            return environment
        }

        private func failure(
            of image: OCI.Distribution.Reference,
            platform: OCI.Image.Platform,
            _ names: Names,
            _ machine: Release.Server.Machine
        ) async -> Swift.String? {
            let engine = machine.engine
            let port: Environment.Name
            do throws(Environment.Name.Error) {
                port = try Environment.Name("PORT")
            } catch {
                return "the check's own values are not valid: \(error)"
            }

            var variables = environment.filter { $0.key != port }
            variables[variable] = "postgres://postgres@\(names.database):5432/\(database.name)?sslmode=disable"
            variables[port] = "\(self.port.value)"
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: names.server, image: image, network: names.network, platform: platform, environment: variables, port: self.port))
            } catch {
                return "the image did not start:\n\(error.text)"
            }
            func log() -> Swift.String {
                let lines = Release.Server.Check.trimmed(engine.log(of: names.server, lines: Self.lines))
                return lines.isEmpty ? "the server wrote nothing" : "the server's last lines:\n\(lines)"
            }
            let stopped = "the server stopped before \(health) answered"
            guard let address = engine.address(of: names.server, port: self.port) else {
                guard engine.state(of: names.server) == .running else { return "\(stopped)\n\(log())" }
                return "the image does not answer on port \(self.port.value)\n\(log())"
            }

            func ask(_ request: Request) async -> Release.Server.Answer {
                let question: Release.Server.Question
                do throws(IETF.RFC.`3986`.Error) { question = try request.question(at: address) } catch {
                    return .init(status: nil, failure: "\(request.target) under the address the engine published is no address: \(error)")
                }
                return await machine.web.ask(question)
            }
            var waits: Cardinal = 1
            while await ask(Request(path: health)).status?.code != 200 {
                guard engine.state(of: names.server) == .running else { return "\(stopped)\n\(log())" }
                guard waits < Self.waits else { return "\(health) did not answer 200 in \(Self.waits) tries\n\(log())" }
                waits += .one
                await machine.pause(.seconds(1))
            }

            var wrong: [Swift.String] = []
            var requests = requests
            if let map {
                let listed = Self.addresses(in: await ask(Request(path: map)).body)
                if listed.isEmpty { wrong.append("\(map) names no address") }
                for path in listed where !requests.contains(where: { $0.path == path && $0.query == nil && $0.host == nil }) {
                    requests.append(.init(path: path))
                }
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
