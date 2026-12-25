#if Server
    extension Release.Server {
        public struct Check: Sendable, Hashable {
            public let database: ISO.`9075`.`2`.Identifier

            public let variable: Environment.Name

            public let environment: [Environment.Name: Swift.String]

            public let port: IETF.RFC.`3986`.URI.Port

            public let health: IETF.RFC.`3986`.URI.Path

            public let requests: [Request]

            public let map: IETF.RFC.`3986`.URI.Path?

            public let replay: Release.Server.Replay?

            public init(
                database: ISO.`9075`.`2`.Identifier,
                variable: Environment.Name,
                environment: [Environment.Name: Swift.String] = [:],
                port: IETF.RFC.`3986`.URI.Port = .init(8080),
                health: IETF.RFC.`3986`.URI.Path = ["health"],
                requests: [Request],
                map: IETF.RFC.`3986`.URI.Path? = nil,
                replay: Release.Server.Replay? = nil
            ) {
                self.database = database
                self.variable = variable
                self.environment = environment
                self.port = port
                self.health = health
                self.requests = requests
                self.map = map
                self.replay = replay
            }
        }
    }

    extension Release.Server.Check {
        static func addresses(in sitemap: Swift.String) -> [IETF.RFC.`3986`.URI.Path] {
            sitemap.split(separator: "<loc>", omittingEmptySubsequences: false).dropFirst().compactMap { piece in
                guard let end = piece.firstRange(of: "</loc>") else { return nil }
                do {
                    let path = try IETF.RFC.`3986`.URI(piece[..<end.lowerBound]).path
                    return path.isEmpty ? [] : path
                } catch {
                    return nil
                }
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

        static let published: IETF.RFC.`3986`.URI.Port = 5432

        func run(
            _ image: OCI.Distribution.Reference,
            after previous: OCI.Distribution.Reference?,
            platform: OCI.Image.Platform,
            name: Swift.String,
            asking: Swift.Bool = true,
            replaying subject: Release.Server.Replay.Subject? = nil,
            _ machine: Release.Server.Machine
        ) async throws(Release.Server.Failure) -> Migrations {
            let names: Names
            do throws(Release.Server.Engine.Name.Error) { names = try Names(name) } catch { throw .unchecked("the check's names are not ones Docker takes: \(error)") }
            machine.engine.remove(names.containers, network: names.network)
            defer { machine.engine.remove(names.containers, network: names.network) }
            if let failure = await serve(names, machine) { throw .unchecked(failure) }

            var before: [Swift.String]?
            var unread = "no image ran before"
            if let previous {
                switch await started(previous, as: names.before, platform: platform, names, machine) {
                case .success: before = migrations(names, machine)
                case .failure(let cause): unread = "the image before, \(previous), did not start here: \(cause.text)"
                }
            }
            let address: IETF.RFC.`3986`.URI.Authority
            switch await started(image, as: names.server, platform: platform, names, machine) {
            case .success(let served): address = served
            case .failure(let cause): throw .unchecked(cause.text)
            }
            let after = migrations(names, machine)
            if asking {
                let asked = await wrong(at: address, names, machine)
                if let failure = asked.failure { throw .unchecked(failure) }
                if let replay, let subject { await replayed(replay, of: subject, asking: asked.requests, at: address, names, machine) }
            }
            guard let before else { return .unknown(unread) }
            return .between(before, after)
        }

        func migrations(_ names: Names, _ machine: Release.Server.Machine) -> [Swift.String] {
            let arguments = ["psql", "--host", "127.0.0.1", "--username", "postgres", "--dbname", database.name, "--no-align", "--tuples-only", "--command", Migrations.statement]
            do throws(Release.Server.Cause) {
                return try machine.engine.execute(arguments, in: names.database).split(separator: "\n").map(Swift.String.init)
            } catch {
                machine.log("check: the migrations of the throwaway database could not be read:\n\(error.text)")
                return []
            }
        }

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
                environment = [try Environment.Name("POSTGRES_HOST_AUTH_METHOD"): "trust"]
            } catch {
                return "the database server's own values are not valid: \(error)"
            }
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: names.database, image: postgres, network: names.network, environment: environment, port: Self.published))
            } catch {
                return "\(postgres) did not start:\n\(error.text)"
            }
            var attempt: Cardinal = 1
            while true {
                do throws(Release.Server.Cause) {
                    _ = try engine.execute(["createdb", "--host", "127.0.0.1", "--username", "postgres", database.name], in: names.database)
                    return nil
                } catch {
                    guard attempt < Self.creations else { return "the database \(database.name) was not created in \(Self.creations) tries:\n\(error.text)" }
                }
                attempt += .one
                await machine.pause(.seconds(1))
            }
        }

        private func log(of container: Release.Server.Engine.Name, _ machine: Release.Server.Machine) -> Swift.String {
            let lines = Swift.String(machine.engine.log(of: container, lines: Self.lines).trimming(where: \.isWhitespace))
            return lines.isEmpty ? "the server wrote nothing" : "the server's last lines:\n\(lines)"
        }

        private func started(
            _ image: OCI.Distribution.Reference,
            as container: Release.Server.Engine.Name,
            platform: OCI.Image.Platform,
            _ names: Names,
            _ machine: Release.Server.Machine
        ) async -> Result<IETF.RFC.`3986`.URI.Authority, Release.Server.Cause> {
            let engine = machine.engine
            let port: Environment.Name
            do throws(Environment.Name.Error) {
                port = try Environment.Name("PORT")
            } catch {
                return .failure(.init("the check's own values are not valid: \(error)"))
            }
            var variables = environment.filter { $0.key != port }
            variables[variable] = "postgres://postgres@\(names.database):5432/\(database.name)?sslmode=disable"
            variables[port] = "\(self.port.value)"
            do throws(Release.Server.Cause) {
                try engine.start(.init(name: container, image: image, network: names.network, platform: platform, environment: variables, port: self.port))
            } catch {
                return .failure(.init("the image did not start:\n\(error.text)"))
            }
            let stopped = "the server stopped before \(health) answered"
            guard let address = engine.address(of: container, port: self.port) else {
                let why = engine.state(of: container) == .running ? "the image does not answer on port \(self.port.value)" : stopped
                return .failure(.init("\(why)\n\(log(of: container, machine))"))
            }
            var waits: Cardinal = 1
            while await ask(Request(path: health), at: address, machine).status?.code != 200 {
                guard engine.state(of: container) == .running else { return .failure(.init("\(stopped)\n\(log(of: container, machine))")) }
                guard waits < Self.waits else { return .failure(.init("\(health) did not answer 200 in \(Self.waits) tries\n\(log(of: container, machine))")) }
                waits += .one
                await machine.pause(.seconds(1))
            }
            return .success(address)
        }

        func ask(_ request: Request, at address: IETF.RFC.`3986`.URI.Authority, _ machine: Release.Server.Machine) async -> Release.Server.Answer {
            let question: Release.Server.Question
            do throws(IETF.RFC.`3986`.Error) { question = try request.question(at: address) } catch {
                return .init(status: nil, failure: "\(request.target) under the address the engine published is no address: \(error)")
            }
            return await machine.web.ask(question)
        }

        private func wrong(
            at address: IETF.RFC.`3986`.URI.Authority,
            _ names: Names,
            _ machine: Release.Server.Machine
        ) async -> (requests: [Request], failure: Swift.String?) {
            var wrong: [Swift.String] = []
            var requests = requests
            if let map {
                let listed = Self.addresses(in: await ask(Request(path: map), at: address, machine).body)
                if listed.isEmpty { wrong.append("\(map) names no address") }
                for path in listed where !requests.contains(where: { $0.path == path && $0.query == nil && $0.host == nil }) {
                    requests.append(.init(path: path))
                }
            }
            for request in requests {
                let answer = await ask(request, at: address, machine)
                if answer.status?.code != request.status.code { wrong.append("\(request.name) answers \(answer.code), not \(request.status.code)") }
            }
            guard wrong.isEmpty else { return (requests, ([log(of: names.server, machine)] + wrong).joined(separator: "\n")) }
            machine.log("check: \(requests.count) requests answer as expected")
            return (requests, nil)
        }
    }
#endif
