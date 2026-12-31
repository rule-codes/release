#if Server
    import Product_Macro
    extension Release {
        @Memberwise
        public struct Server: Sendable, Hashable {
            public let product: Package.Product.Name

            public let repository: IETF.RFC.`3986`.URI

            public let image: OCI.Distribution.Reference

            public let health: IETF.RFC.`3986`.URI

            public let toolchain: Toolchain

            public let platform: OCI.Image.Platform

            public let database: Database?

            @Default(nil) public let folder: Path::Path?

            @Default(nil) public let page: Page?

            @Default(nil) public let check: Check?

            @Default([]) public let own: [Package.Resolution.Reference.Identity]

            @Default([]) public let after: [Dependency]

            @Default([]) public let required: [Test]

            @Default([]) public let live: [Check.Request]

            @Default(nil) public let publication: Publication?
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
            var mark = machine.elapsed()
            func took(_ step: Swift.String) {
                let now = machine.elapsed()
                machine.log("time: \(step) took \(Self.time(from: mark, to: now))")
                mark = now
            }
            let checkout: Checkout
            do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
            for line in checkout.lines { machine.log(line) }
            took("the fetch")
            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []

            let pins: [Pin]
            let commit: Commit
            do throws(Cause) {
                pins = try machine.builder.resolve(only: [])
                commit = try machine.source.commit(Self.resolution)
            } catch { throw .unresolved(error.text) }
            took("the resolve")
            guard commit.id != checkout.head else {
                machine.log("every package is already at its latest; there is nothing to record. To release this commit and no newer one, give the order: at \(checkout.head)")
                return .recorded
            }
            let moved = Pin.moved(from: before, to: pins)
            machine.log("updating every package to its latest:\n" + moved.joined(separator: "\n"))
            try machine.current(ticket)
            if page != nil {
                do throws(Cause) { try machine.builder.fetch() } catch { throw .unresolved(Self.since(moved) + error.text) }
                took("the web client's resolve")
                try machine.current(ticket)
            }
            try await test(moved, machine)
            took("the tests")
            try machine.current(ticket)
            do throws(Cause) { try machine.builder.build() } catch { throw .unbuilt(Self.since(moved) + error.text) }
            took("the Linux build")
            try machine.current(ticket)
            if page != nil {
                do throws(Cause) { try machine.builder.page() } catch { throw .unbuilt(Self.since(moved) + error.text) }
                took("the web client's build")
                try machine.current(ticket)
            }
            keep(commit, machine)
            took("the image")
            try machine.current(ticket)
            let recorded = await record(commit, over: checkout.head, by: .all, saying: "every package at its latest, built and tested; nothing was deployed", machine)
            if recorded == .unrecorded {
                try machine.current(ticket)
                guard preserve(commit, machine) else { return .unrecorded }
                machine.log("main holds the tested commit in its history and keeps its own package list")
            }
            machine.log("the tested commit and its package list are on main. To release exactly these, give the order: at \(commit.id)")
            return .recorded
        }

        private func keep(_ commit: Commit, _ machine: Machine) {
            do throws(Failure) {
                let tag = try packaged(commit, machine)
                machine.log("\(tag) is kept: a release at \(commit.short) does not build it again")
            } catch {
                machine.log("\(commit.short) keeps no image, so a release of it builds one:\n\(error.reason)")
            }
            machine.registry.prune(keeping: Self.kept)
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
            let names = Check.Names(product.underlying)
            machine.engine.remove(names.containers, network: names.network)
            defer { machine.engine.remove(names.containers, network: names.network) }
            if let failure = await check.serve(names, machine) { throw .init(failure) }
            guard let port = machine.engine.address(of: names.database, port: Check.published)?.port else {
                throw .init("the throwaway database publishes no port")
            }
            try tests([
                try Check.variable("POSTGRES_HOST"): "127.0.0.1",
                try Check.variable("POSTGRES_PORT"): "\(port.value)",
                try Check.variable("POSTGRES_USER"): "postgres",
                try Check.variable("POSTGRES_DB"): check.database.name,
            ])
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
            let text = try machine.engine.run(product, arguments, in: image, platform: platform, environment: [:], reaching: .nothing)
            guard !text.allSatisfy(\.isWhitespace) else { throw .init("\(product.underlying) \(arguments.joined(separator: " ")) printed nothing") }
            return text
        }
    }
#endif

#if Server
    extension Release.Server {
        public func backup(_ machine: Machine) throws(Failure) -> Backup {
            guard let database else { throw .unsaved("the release of \(product.underlying) states that it has no database") }
            let backup: Backup
            do throws(Cause) {
                backup = try machine.vault.dump(database.schemas, at: try machine.host.address(of: database.addon))
            } catch { throw .unsaved(error.text) }
            machine.log("backup \(backup.file)")
            do throws(Cause) {
                for retention in try machine.vault.retained() { machine.log(retention.line) }
            } catch {
                machine.log("the kept backups could not be listed:\n\(error.text)")
            }
            return backup
        }

        public func restore(_ machine: Machine, _ commit: Git.Object.ID? = nil) async throws(Failure) -> Proof {
            guard let database else { throw .unrestored("the release of \(product.underlying) states that it has no database") }
            let ticket = machine.ticket()
            defer { if let ticket { machine.queue.give(back: ticket) } }
            do throws(Failure) {
                let mode: Mode = commit.map { .back($0) } ?? .normal
                if let ticket { try await turn(ticket, mode, machine) }
                let checkout: Checkout
                do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
                for line in checkout.lines { machine.log(line) }
                if let commit { try admit(commit, over: checkout.head, mode, machine) }
                let running = machine.registry.healthy().first ?? machine.host.running()
                let made = try made(checkout, ticket, mode, running, machine) { _ in }
                try machine.current(ticket)
                let newest: Backup?
                do throws(Cause) { newest = try machine.vault.newest() } catch { throw .unrestored(error.text) }
                guard let newest else { throw .unrestored("there is no backup in \(database.backup); the order backup makes one") }
                return try prove(newest, of: database, commit: made.commit, tag: made.tag, machine)
            } catch {
                try machine.current(ticket)
                throw error
            }
        }

        func secure(_ commit: Commit, _ tag: OCI.Distribution.Reference, migrating named: [Migration], _ machine: Machine) throws(Failure) -> Proof? {
            guard let database else {
                guard named.isEmpty else { throw .unexpected("the release of \(product.underlying) states that it has no database, so it runs none") }
                return nil
            }
            let backup = try backup(machine)
            let proof = try prove(backup, of: database, commit: commit, tag: tag, machine)
            var file: Migration.File?
            do throws(Cause) { file = try machine.source.migrating(at: commit.id) } catch {
                machine.log("the file of migration names was not read, so only the order names any:\n\(error.text)")
            }
            if let refusal = Migration.refusal(running: proof.migrations, named: named, file: file) { throw .unexpected(refusal) }
            for line in Migration.sources(running: proof.migrations, named: named, file: file) { machine.log(line) }
            try fresh(backup, machine)
            return proof
        }

        func hold(_ proof: Proof, _ machine: Machine) throws(Failure) {
            guard !proof.migrations.isEmpty else { return }
            do throws(Cause) { try machine.vault.hold(proof.backup, migrations: proof.migrations) } catch {
                throw .unsaved("\(proof.backup.file) could not be marked to be kept:\n\(error.text)")
            }
            machine.log(Backup.Retention(backup: proof.backup, newest: false, migrations: proof.migrations).line)
        }

        func fresh(_ backup: Backup, _ machine: Machine) throws(Failure) {
            let age = machine.now() - backup.made
            guard age <= Backup.life else { throw .outdated("\(backup.file) was made \(age.components.seconds / 60) minutes ago") }
        }

        private func prove(
            _ backup: Backup,
            of database: Database,
            commit: Commit,
            tag: OCI.Distribution.Reference,
            _ machine: Machine
        ) throws(Failure) -> Proof {
            do throws(Cause) {
                let scratch = try machine.vault.restore(backup, schemas: database.schemas)
                let migrations: [Migration]
                do throws(Cause) {
                    migrations = try migrated(scratch, database, tag, machine)
                } catch {
                    do throws(Cause) { try machine.vault.drop(scratch) } catch {
                        machine.log("the scratch database \(scratch.name.name) was not dropped, and holds a copy of the data:\n\(error.text)")
                    }
                    throw error
                }
                try machine.vault.drop(scratch)
                let proof = Proof(backup: backup, commit: commit.id, made: machine.now(), migrations: migrations)
                try machine.vault.record(proof)
                let said = migrations.isEmpty ? "none" : migrations.map(\.name).joined(separator: "; ")
                machine.log("the restore of \(backup.file) is proved; migrations that \(commit.short) runs on it: \(said)")
                return proof
            } catch {
                throw .unrestored(error.text)
            }
        }

        private func migrated(_ scratch: Scratch, _ database: Database, _ tag: OCI.Distribution.Reference, _ machine: Machine) throws(Cause) -> [Migration] {
            let before = Swift.Set(try machine.vault.migrations(in: scratch))
            let shape = try machine.vault.objects(in: scratch)
            do throws(Cause) {
                _ = try machine.engine.run(
                    product,
                    database.migrating,
                    in: tag,
                    platform: platform,
                    environment: [database.variable: "\(scratch.address)"],
                    reaching: .machine
                )
            } catch {
                throw .init("the migrations of \(tag) failed on the restored backup:\n\(Cause.closed(error.text))")
            }
            let after = try machine.vault.migrations(in: scratch)
            guard !after.isEmpty else { throw .init("no migration is recorded in the restored database after \(tag) migrated it, so it is not known what a release would run") }
            let recorded = after.filter { !before.contains($0) }
            return recorded.isEmpty ? Migration.unrecorded(from: shape, to: try machine.vault.objects(in: scratch)) : recorded
        }
    }
#endif
