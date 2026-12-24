#if Server
    extension Release {
        public struct Server: Sendable, Hashable {
            public let product: Package.Product.Name

            public let repository: IETF.RFC.`3986`.URI

            public let image: OCI.Distribution.Reference

            public let health: IETF.RFC.`3986`.URI

            public let toolchain: Toolchain

            public let platform: OCI.Image.Platform

            public let folder: Path::Path?

            public let check: Check?

            public let own: [Package.Resolution.Reference.Identity]

            public let after: [Dependency]

            public let required: [Test]

            public let live: [Check.Request]

            public let publication: Publication?

            public init(
                product: Package.Product.Name,
                repository: IETF.RFC.`3986`.URI,
                image: OCI.Distribution.Reference,
                health: IETF.RFC.`3986`.URI,
                toolchain: Toolchain,
                platform: OCI.Image.Platform,
                folder: Path::Path? = nil,
                check: Check? = nil,
                own: [Package.Resolution.Reference.Identity] = [],
                after: [Dependency] = [],
                required: [Test] = [],
                live: [Check.Request] = [],
                publication: Publication? = nil
            ) {
                self.after = after
                self.required = required
                self.live = live
                self.publication = publication
                self.product = product
                self.repository = repository
                self.image = image
                self.health = health
                self.toolchain = toolchain
                self.platform = platform
                self.folder = folder
                self.check = check
                self.own = own
            }
        }
    }

    extension Release.Server {
        public static let kept: Cardinal = 3

        public static let backtracer: Path::Path = "swift-backtrace-static"

        public static let resources: Path::Path = "resources"

        public static let resolution = "Resolve every dependency to its latest for the release"

        public static let owned = "Resolve the product's own packages to their latest for the release"
    }
#endif

#if Server
    extension Release.Server {
        public func rollback(_ machine: Machine) async throws(Failure) -> OCI.Distribution.Reference {
            let ticket = machine.queue.take()
            defer { if let ticket { machine.queue.give(back: ticket) } }
            if let ticket { await clear(ticket, machine) }
            let running = machine.host.running()
            guard let image = machine.registry.healthy().first(where: { $0 != running }) else { throw .unkept }
            machine.log("rolling back to \(image) (running: \(running.map { "\($0)" } ?? "nothing")); the database is not restored")
            let deployment = try await start(image, ticket, machine)
            try await finish(deployment, image: image, previous: running, ticket, machine)
            let wrong = try await wrong(ticket, machine)
            guard wrong.isEmpty else { throw .unanswered(wrong.joined(separator: "\n")) }
            do throws(Cause) { try machine.registry.settle(previous: nil, healthy: image) } catch {
                machine.log("the image could not be marked as the healthy one:\n\(error.text)")
            }
            machine.log("rolled back to \(image); before it: \(running.map { "\($0)" } ?? "nothing")")
            return image
        }

        func clear(_ ticket: Cardinal, _ machine: Machine) async {
            while true {
                var handing = false
                for other in machine.queue.others(than: ticket) {
                    switch other.phase {
                    case .building, .following:
                        guard machine.queue.move(other.number, from: other.phase, to: .stopped) else {
                            handing = true
                            continue
                        }
                        machine.log("ended release \(other.number) for this rollback")
                        machine.queue.end(other, whole: false)

                    case .handing: handing = true
                    case .stopped: continue
                    }
                }
                guard handing else { return }
                await machine.pause(Waits.turn)
            }
        }
    }
#endif

#if Server
    extension Release.Server {
        public func update(_ machine: Machine) async throws(Failure) -> Outcome.Pins {
            let ticket = machine.ticket()
            defer { if let ticket { machine.queue.give(back: ticket) } }
            do throws(Failure) {
                if let ticket { try await turn(ticket, .normal, machine) }
                return try await updated(ticket, machine)
            } catch {
                try machine.current(ticket)
                throw error
            }
        }

        func updated(_ ticket: Cardinal?, _ machine: Machine) async throws(Failure) -> Outcome.Pins {
            let checkout: Checkout
            do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
            for line in checkout.lines { machine.log(line) }
            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []

            let pins: [Pin]
            let commit: Commit
            do throws(Cause) {
                pins = try machine.builder.resolve(only: [])
                commit = try machine.source.commit(Self.resolution)
            } catch { throw .unresolved(error.text) }
            guard commit.id != checkout.head else {
                machine.log("every package is already at its latest; there is nothing to record")
                return .recorded
            }
            let moved = Pin.moved(from: before, to: pins)
            machine.log("updating every package to its latest:\n" + moved.joined(separator: "\n"))
            try machine.current(ticket)
            do throws(Cause) { try machine.builder.build() } catch { throw .unbuilt(Self.since(moved) + error.text) }
            try machine.current(ticket)
            try await test(moved, machine)
            try machine.current(ticket)
            let recorded = await record(commit, over: checkout.head, by: .all, saying: "every package at its latest, built and tested; nothing was deployed", machine)
            if recorded == .unrecorded { try machine.current(ticket) }
            return recorded
        }

        func test(_ moved: [Swift.String], _ machine: Machine) async throws(Failure) {
            do throws(Cause) {
                try await beside(machine) { environment throws(Cause) in try machine.builder.test(environment: environment) }
            } catch {
                throw .untested(Self.since(moved) + error.text)
            }
        }

        func prove(_ moved: [Swift.String], _ machine: Machine) async throws(Failure) {
            var running: Test?
            do throws(Cause) {
                try await beside(machine) { environment throws(Cause) in
                    for test in required {
                        running = test
                        try machine.builder.require(test, environment: environment)
                        machine.log("required test \(test.filter) passed")
                    }
                }
            } catch {
                throw .unproven(running.map { [$0] } ?? required, Self.since(moved) + error.text)
            }
        }

        private func beside(_ machine: Machine, _ tests: ([Environment.Name: Swift.String]) throws(Cause) -> Void) async throws(Cause) {
            guard let check else {
                machine.log("WARNING: the server names no check, so no database runs beside its tests, and a test that needs one is skipped")
                return try tests([:])
            }
            let names: Check.Names
            do throws(Engine.Name.Error) { names = try Check.Names(product.underlying) } catch { throw .init("the database's names are not ones Docker takes: \(error)") }
            machine.engine.remove(names.containers, network: names.network)
            defer { machine.engine.remove(names.containers, network: names.network) }
            if let failure = await check.serve(names, machine) { throw .init(failure) }
            guard let port = machine.engine.address(of: names.database, port: Check.published)?.port else {
                throw .init("the throwaway database publishes no port")
            }
            let environment: [Environment.Name: Swift.String]
            do throws(Environment.Name.Error) {
                environment = [
                    try Environment.Name("POSTGRES_HOST"): "127.0.0.1",
                    try Environment.Name("POSTGRES_PORT"): "\(port.value)",
                    try Environment.Name("POSTGRES_USER"): "postgres",
                    try Environment.Name("POSTGRES_DB"): check.database.name,
                ]
            } catch {
                throw .init("the database's own values are not valid: \(error)")
            }
            try tests(environment)
        }

        func publish(from image: OCI.Distribution.Reference, _ machine: Machine) {
            guard let publication else { return }
            let repository = publication.repository
            do throws(Cause) {
                var texts: [Git.Path: Swift.String] = [:]
                for file in publication.files { texts[file.path] = try printed(file.arguments, by: image, machine) }
                let subject = Swift.String(try printed(publication.subject, by: image, machine).trimming(where: \.isWhitespace))
                guard !subject.contains(where: \.isNewline) else { throw .init("the subject is more than one line:\n\(subject)") }
                switch try machine.publisher.publish(texts, subject: subject, to: publication) {
                case .committed(let commit): machine.log("published \(texts.count) files to \(repository) as \(Self.abbreviated(commit)): \(subject)")
                case .unchanged: machine.log("\(repository) holds these files already; its token still works")

                case .tokenless:
                    let account = publication.token.account.map { ", account \($0)" } ?? ""
                    machine.log("nothing was published to \(repository): the login keychain holds no item of service \(publication.token.service)\(account)")
                }
            } catch {
                machine.log("the files were not published to \(repository); the release stands:\n\(error.text)")
            }
        }

        private func printed(_ arguments: [Swift.String], by image: OCI.Distribution.Reference, _ machine: Machine) throws(Cause) -> Swift.String {
            let text = try machine.engine.run(product, arguments, in: image, platform: platform)
            guard !text.allSatisfy(\.isWhitespace) else { throw .init("\(product.underlying) \(arguments.joined(separator: " ")) printed nothing") }
            return text
        }
    }
#endif
