#if Server
    extension Release.Server {

        public func run(_ machine: Machine, stopping: Swift.Bool = false) async throws(Failure) -> Outcome {
            let ticket = machine.queue.take()
            if ticket == nil {
                machine.log("no ticket could be taken in the release queue; this release does not wait for others")
            }
            defer { if let ticket { machine.queue.give(back: ticket) } }
            if let ticket {
                let waiting = machine.elapsed()
                try await wait(ticket, machine)
                machine.log("time: the wait for other releases took \(Self.seconds(machine.elapsed() - waiting)) s")
            }
            return try await release(ticket, stopping: stopping, machine)
        }

        func wait(_ ticket: Cardinal, _ machine: Machine) async throws(Failure) {
            var announced = false
            while true {
                let others = machine.queue.others(than: ticket)
                try Self.replaced(ticket, among: others)
                guard others.contains(where: { $0.number < ticket }) else { return }
                if !announced {
                    machine.log("another release of this product runs; this release waits for its turn as ticket \(ticket)")
                    announced = true
                }
                await machine.pause(Waits.interval)
            }
        }

        static func replaced(_ ticket: Cardinal, among others: [Ticket]) throws(Failure) {
            guard let newest = others.filter({ $0.number > ticket }).max(by: { $0.number < $1.number }) else { return }
            let process = newest.process.map { "\($0)" } ?? "unknown"
            throw .replaced("the release queued after it as ticket \(newest.number), by process \(process)")
        }

        public func rollback(_ machine: Machine) async throws(Failure) -> OCI.Distribution.Reference {
            let ticket = machine.queue.take()
            defer { if let ticket { machine.queue.give(back: ticket) } }
            if let ticket { try await wait(ticket, machine) }
            guard let image = machine.registry.retained() else { throw .unkept }
            let running = machine.host.running()
            if running == image {
                machine.log("\(image) already runs")
                return image
            }
            machine.log("rolling back to \(image) (running: \(running.map { "\($0)" } ?? "nothing")); the database is not restored")
            let deployment = try await start(image, machine)
            machine.log("the host started deployment \(deployment.id) of \(image)")
            try await finish(deployment, image: image, previous: running, machine)
            machine.log("rolled back to \(image); before it: \(running.map { "\($0)" } ?? "nothing")")
            return image
        }

        func release(_ ticket: Cardinal?, stopping: Swift.Bool, _ machine: Machine) async throws(Failure) -> Outcome {
            let began = machine.elapsed()
            var mark = began
            func took(_ step: Swift.String) {
                let now = machine.elapsed()
                machine.log("time: \(step) took \(Self.seconds(now - mark)) s")
                mark = now
            }

            let checkout: Checkout
            do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
            for path in checkout.discarded { machine.log("discarded a local change in the clone: \(path)") }
            took("the fetch")

            do throws(Cause) { try machine.registry.ready() } catch { throw .unready("Docker or the registry is not ready:\n\(error.text)") }
            do throws(Cause) { try machine.host.ready() } catch { throw .unready("the host is not ready:\n\(error.text)") }
            took("the sign-in check")

            var unmet: [Swift.String] = []
            for dependency in after {
                if let reason = await dependency.unmet(machine) { unmet.append(reason) }
            }
            guard unmet.isEmpty else { throw .premature(unmet.joined(separator: "\n")) }

            var served: Check.Names?
            defer { if let served { machine.engine.remove([served.server, served.database], network: served.network) } }
            if let check {
                let names: Check.Names
                do throws(Engine.Name.Error) { names = try Check.Names("\(product.underlying)-\(Self.abbreviated(checkout.head))") } catch {
                    throw .untested("the database server's names are not ones Docker takes: \(error)")
                }
                machine.engine.remove([names.server, names.database], network: names.network)
                served = names
                if let failure = await check.serve(names, machine) { throw .untested(failure) }
                took("the database server")
            }

            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []
            let previous = machine.host.running()
            let running = previous.map { "\($0)" } ?? "nothing"
            let routes = routes(keeping: before, machine)
            var made: (commit: Commit, tag: OCI.Distribution.Reference)?
            for (index, route) in routes.enumerated() {
                let only = route.only
                try Self.current(ticket, head: checkout.head, machine)
                let pins: [Pin]
                do throws(Failure) {
                    pins = route == .pinned ? before : try resolve(only, machine)
                } catch {
                    guard index + 1 < routes.count else { throw error }
                    machine.log("this route did not resolve, so the release tries \(routes[index + 1].described):\n\(error.reason)")
                    continue
                }
                let commit: Commit
                do throws(Cause) { commit = try machine.source.commit(only.isEmpty ? Self.resolution : Self.owned) } catch { throw .unresolved(error.text) }
                let moved = Pin.moved(from: before, to: pins)
                machine.log(
                    "release \(commit.id) with \(route.released) (running: \(running))"
                )
                took("the update")

                try Self.current(ticket, head: checkout.head, machine)

                if let kept = machine.registry.kept(tree: commit.tree) {
                    machine.log("\(kept) was built and tested from this tree \(commit.tree); it is not built or tested again")
                    made = (commit, kept)
                    break
                }
                let tag: OCI.Distribution.Reference
                do throws(OCI.Distribution.Tag.Error) {
                    tag = OCI.Distribution.Reference(registry: image.registry, name: image.name, tag: try .init(commit.short))
                } catch {
                    throw .unbuilt("\(commit.short) is no image tag: \(error)")
                }
                do throws(Failure) {
                    try await build(tag, commit: commit, head: checkout.head, moved: moved, served: served, machine)
                } catch {
                    guard index + 1 < routes.count, error.falls else { throw error }
                    machine.log("this route failed, so the release tries \(routes[index + 1].described):\n\(error.reason)")
                    continue
                }
                took("the build, the tests and the image")
                made = (commit, tag)
                break
            }
            guard let (commit, tag) = made else { throw .unresolved("no route of the release was tried") }

            if let check, let served {
                try await check.run(tag, platform: platform, served: served, machine)
                took("the check")
            }

            try Self.current(ticket, head: checkout.head, machine)
            let digest: OCI.Distribution.Reference
            if stopping {
                throw .stopped("\(tag) was built and checked, and is not pushed, as asked; the commit \(commit.short) is not recorded")
            }
            digest = try await push(tag, machine)
            machine.log("image \(digest)")
            took("the push")

            let deployment = try await start(digest, machine)
            machine.log("the host started deployment \(deployment.id) of \(digest)")
            do throws(Failure) { try await finish(deployment, image: digest, previous: previous, machine) } catch {
                _ = record(commit, over: checkout.head, machine)
                throw error
            }
            took("the deployment")
            try await confirm(digest, previous: previous, commit: commit, over: checkout.head, machine)
            let recorded = record(commit, over: checkout.head, machine)

            do throws(Cause) { try machine.registry.settle(previous: previous, healthy: digest) } catch {
                machine.log("the previous image could not be kept for a rollback:\n\(error.text)")
            }
            machine.registry.prune(keeping: Self.kept)
            machine.log("time: the release took \(Self.seconds(machine.elapsed() - began)) s")
            machine.log("released \(commit.id) as \(digest); before it: \(running)")
            return Outcome(commit: commit.id, image: digest, previous: previous, pins: recorded)
        }

        static func names(_ identities: [Package.Resolution.Reference.Identity]) -> Swift.String {
            identities.map(\.underlying).joined(separator: ", ")
        }

        func resolve(_ only: [Package.Resolution.Reference.Identity], _ machine: Machine) throws(Failure) -> [Pin] {
            do throws(Cause) { return try machine.builder.resolve(only: only) } catch { throw .unresolved(error.text) }
        }

        func routes(keeping before: [Pin], _ machine: Machine) -> [Route] {
            let fresh = machine.builder.fresh(Self.resolution, within: Self.day)
            guard !own.isEmpty else { return fresh && !before.isEmpty ? [.pinned, .all] : [.all] }
            return fresh ? [.own(own), .all] : [.all, .own(own)]
        }

        func push(_ tag: OCI.Distribution.Reference, _ machine: Machine) async throws(Failure) -> OCI.Distribution.Reference {
            var attempt: Cardinal = 1
            while true {
                do throws(Cause) { return try machine.registry.push(tag) } catch {
                    let said = error.text.lowercased()
                    guard attempt < Waits.pushes, !said.contains("denied"), !said.contains("unauthorized") else { throw .unpushed(error.text) }
                    machine.log("the push of \(tag) failed; trying again after \(Self.seconds(Waits.interval)) s:\n\(error.text)")
                    await machine.pause(Waits.interval)
                    attempt += .one
                }
            }
        }

        func build(_ tag: OCI.Distribution.Reference, commit: Commit, head: Git.Object.ID, moved: [Swift.String], served: Check.Names?, _ machine: Machine) async throws(Failure) {
            let since = moved.isEmpty ? "" : "\nThe pins that moved since the last release:\n" + moved.joined(separator: "\n")
            let census = await tested(at: head, machine)
            if case .red(let checked, let detail) = census {
                throw .untested("census's \(Census.kind) check of \(Self.abbreviated(checked)) is red; nothing was built:\n\(detail)")
            }
            if case .green(let checked, let at) = census, check == nil {
                machine.log("tests: census's \(Census.kind) check of \(Self.abbreviated(checked)) is green (\(Self.shown(at))); they are not run again")
            } else {
                if check == nil {
                    machine.log("tests: census holds no \(Census.kind) result of \(Self.abbreviated(head)) or a later head of main; they run once, before the build")
                } else {
                    machine.log("tests: they run once, before the build, with the database server of the check; census's result does not stand for them")
                }
                let examining = machine.elapsed()
                let summary: [Swift.String]
                var environment: [Environment.Name: Swift.String] = [:]
                if let check, let served {
                    guard let values = check.testing(served, machine) else { throw .untested("the database server publishes no port for the tests") }
                    environment = values
                }
                do throws(Cause) { summary = try machine.builder.test(environment: environment) } catch { throw .untested(error.text + since) }
                machine.log("time: the tests took \(Self.seconds(machine.elapsed() - examining)) s")
                for line in summary { machine.log("tests: " + line) }
                let skipped = Self.skipped(in: summary)
                guard skipped.isEmpty else {
                    throw .untested("tests were skipped, so this release is not tested; nothing was built:\n" + skipped.joined(separator: "\n"))
                }
                machine.log("tested these pins on this machine with Swift \(toolchain.version): they are the ones built and shipped")
            }
            let compiling = machine.elapsed()
            do throws(Cause) { try machine.builder.build() } catch { throw .unbuilt(error.text + since) }
            machine.log("time: the Linux build took \(Self.seconds(machine.elapsed() - compiling)) s")
            do throws(Cause) { try machine.registry.build(tag, tree: commit.tree) } catch { throw .unbuilt(error.text) }
        }

        static func skipped(in summary: [Swift.String]) -> [Swift.String] {
            summary.filter { line in
                line.lowercased().contains("skipped") && !line.hasPrefix("Executed ") && !line.hasPrefix("Test run with")
            }
        }

        static func shown(_ address: IETF.RFC.`3986`.URI?) -> Swift.String {
            address.map { "\($0)" } ?? "(no address)"
        }

        func tested(at head: Git.Object.ID, _ machine: Machine) async -> Census? {
            guard let repository = Census.repository(of: repository) else { return nil }
            let question: Question
            do throws(IETF.RFC.`3986`.Error) { question = try Census.question(repository) } catch { return nil }
            let answer = await machine.web.ask(question)
            guard answer.status?.code == 200 else { return nil }
            return Census.answer(answer.body, at: head) { checked in machine.source.follows(checked, head) }
        }

        func start(_ digest: OCI.Distribution.Reference, _ machine: Machine) async throws(Failure) -> Deployment {
            var said: [Swift.String] = []
            var handed: Git.Object.ID?
            var attempt: Cardinal = 1
            while true {
                let known = Swift.Set((Self.deployments(machine) ?? []).map(\.id.underlying))
                let handover: Handover
                do throws(Cause) { handover = try machine.host.deploy(digest) } catch { throw .refused(error.text) }
                handed = handover.commit
                said.append(handover.said)
                var looks: Cardinal = 0
                while looks < Waits.start {
                    if let deployment = Self.deployments(machine)?.last(where: { $0.commit == handover.commit && !known.contains($0.id.underlying) }) {
                        return deployment
                    }
                    await machine.pause(Waits.interval)
                    looks += .one
                }
                guard attempt == 1 else {
                    let words = said.map { $0.isEmpty ? "(nothing)" : $0 }.joined(separator: "\n--- the second handover:\n")
                    throw .unstarted(commit: handed, said: words)
                }
                machine.log("the host started no deployment of \(Self.abbreviated(handover.commit)) in \(Waits.start) looks; handing it over once more")
                attempt += .one
            }
        }

        static func deployments(_ machine: Machine) -> [Deployment]? {
            do throws(Cause) { return try machine.host.deployments() } catch {
                machine.log("the host's deployments could not be read; looking again:\n\(error.text)")
                return nil
            }
        }

        static func current(_ ticket: Cardinal?, head: Git.Object.ID, _ machine: Machine) throws(Failure) {
            if let ticket { try replaced(ticket, among: machine.queue.others(than: ticket)) }
            if let newest = newest(machine), newest != head {
                throw .replaced("the release of main's newer head \(newest)")
            }
        }

        static func newest(_ machine: Machine) -> Git.Object.ID? {
            do throws(Cause) { return try machine.source.newest() } catch {
                machine.log("main's newest head could not be read; this release goes on:\n\(error.text)")
                return nil
            }
        }

        func record(_ commit: Commit, over head: Git.Object.ID, _ machine: Machine) -> Outcome.Pins {
            switch machine.source.record(commit.id, over: head) {
            case .recorded:
                machine.log("main records \(commit.short), the pins of what the host runs now")
                return .recorded

            case .moved(let newer):
                machine.log("main moved to \(Self.abbreviated(newer)) since the fetch: the pins commit \(commit.short) is not on main; the next release resolves again")
                return .unrecorded

            case .refused(let cause):
                machine.log("main refused the pins commit \(commit.short):\n\(cause.text)")
                return .unrecorded
            }
        }

        func finish(_ deployment: Deployment, image: OCI.Distribution.Reference, previous: OCI.Distribution.Reference?, _ machine: Machine) async throws(Failure) {
            var state = deployment.state
            var looks: Cardinal = 0
            while state == .working, looks < Waits.deployment {
                await machine.pause(Waits.interval)
                looks += .one
                if let now = Self.deployments(machine)?.last(where: { $0.id == deployment.id }) { state = now.state }
            }
            switch state {
            case .failed(let name):
                throw .undeployed(deployment: deployment.id, state: name, image: image, previous: previous)

            case .working:
                throw .undeployed(deployment: deployment.id, state: "still deploying after \(Waits.deployment) looks", image: image, previous: previous)

            case .running:
                break
            }
            var answer = await machine.web.ask(Question(address: health))
            var asks: Cardinal = 1
            while answer.status?.code != 200, asks < Waits.health {
                await machine.pause(Waits.interval)
                answer = await machine.web.ask(Question(address: health))
                asks += .one
            }
            guard answer.status?.code == 200 else {
                let failure = answer.failure.isEmpty ? "" : " (\(answer.failure))"
                throw .unhealthy(image: image, previous: previous, answer: "\(answer.code)\(failure) after \(asks) asks")
            }
            machine.log("\(health) answers 200")
        }

        static func seconds(_ duration: Swift.Duration) -> Int64 { duration.components.seconds }
    }

    extension Release.Server {
        public enum Waits {}
    }

    extension Release.Server.Waits {
        public static let interval: Swift.Duration = .seconds(10)

        public static let start: Cardinal = 12

        public static let deployment: Cardinal = 60

        public static let pushes: Cardinal = 3

        public static let health: Cardinal = 30

        public static let answers: Cardinal = 3
    }
#endif
