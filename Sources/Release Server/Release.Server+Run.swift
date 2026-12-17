#if Server
    extension Release.Server {
        public enum Waits {
            public static let interval: Swift.Duration = .seconds(10)

            public static let start = 12

            public static let deployment = 60

            public static let health = 30

            public static let tests = 360
        }

        public func run(_ machine: Machine) async throws(Failure) -> Outcome {
            let ticket = machine.queue.take()
            if ticket == nil {
                machine.log("no ticket could be taken in the release queue; this release does not wait for others")
            }
            defer { if let ticket { machine.queue.give(back: ticket) } }
            if let ticket { try await wait(ticket, machine) }
            return try await release(ticket, machine)
        }

        func wait(_ ticket: Int, _ machine: Machine) async throws(Failure) {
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

        static func replaced(_ ticket: Int, among others: [Ticket]) throws(Failure) {
            guard let newest = others.filter({ $0.number > ticket }).max(by: { $0.number < $1.number }) else { return }
            throw .replaced("the release queued after it as ticket \(newest.number), by process \(newest.process)")
        }

        func release(_ ticket: Int?, _ machine: Machine) async throws(Failure) -> Outcome {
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

            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []
            let previous = machine.host.running()
            let routes = routes(machine)
            var made: (commit: Commit, tag: Swift.String)?
            for (index, only) in routes.enumerated() {
                let pins = try resolve(only, machine)
                let commit: Commit
                do throws(Cause) { commit = try machine.source.commit(only.isEmpty ? Self.resolution : Self.owned) } catch { throw .unresolved(error.text) }
                let moved = Pin.moved(from: before, to: pins)
                machine.log(
                    "release \(commit.id) with \(only.isEmpty ? "every package at its latest" : "the newest " + only.joined(separator: ", ") + " over the pins of the last release") (running: \(previous ?? "nothing"))"
                )
                took("the update")

                if let ticket { try Self.replaced(ticket, among: machine.queue.others(than: ticket)) }
                if let newest = Self.newest(machine), !newest.isEmpty, !checkout.head.isEmpty, newest != checkout.head {
                    throw .replaced("the release of main's newer head \(newest)")
                }

                if let kept = machine.registry.kept(tree: commit.tree) {
                    machine.log("\(kept) was built and tested from this tree \(commit.tree); it is not built or tested again")
                    made = (commit, kept)
                    break
                }
                let tag = "\(image):\(commit.short)"
                do throws(Failure) {
                    try await build(tag, commit: commit, head: checkout.head, moved: moved, machine)
                } catch {
                    guard index + 1 < routes.count, error.falls else { throw error }
                    let next = routes[index + 1]
                    machine.log(
                        "this route failed, so the release tries \(next.isEmpty ? "every package at its latest" : "the pins of the last release with the newest " + next.joined(separator: ", ")):\n\(error.reason)"
                    )
                    continue
                }
                took("the build, the tests and the image")
                made = (commit, tag)
                break
            }
            guard let (commit, tag) = made else { throw .unresolved("no route of the release was tried") }

            if let check {
                try await check.run(tag, platform: platform, name: "\(product)-\(commit.short)", machine)
                took("the check")
            }

            let digest: Swift.String
            do throws(Cause) { digest = try machine.registry.push(tag) } catch { throw .unpushed(error.text) }
            machine.log("image \(digest)")
            took("the push")

            let deployment = try await start(digest, machine)
            machine.log("the host started deployment \(deployment.id) of \(digest)")
            let recorded = record(commit, over: checkout.head, machine)
            try await finish(deployment, image: digest, previous: previous, machine)
            took("the deployment")

            machine.registry.prune(keeping: Self.kept)
            machine.log("time: the release took \(Self.seconds(machine.elapsed() - began)) s")
            machine.log("released \(commit.id) as \(digest); before it: \(previous ?? "nothing")")
            return Outcome(commit: commit.id, image: digest, previous: previous, recorded: recorded)
        }

        func resolve(_ only: [Swift.String], _ machine: Machine) throws(Failure) -> [Pin] {
            do throws(Cause) { return try machine.builder.resolve(only: only) } catch { throw .unresolved(error.text) }
        }

        func routes(_ machine: Machine) -> [[Swift.String]] {
            guard !own.isEmpty else { return [[]] }
            return machine.builder.fresh(Self.resolution, within: Self.day) ? [own, []] : [[], own]
        }

        func build(_ tag: Swift.String, commit: Commit, head: Swift.String, moved: [Swift.String], _ machine: Machine) async throws(Failure) {
            let since = moved.isEmpty ? "" : "\nThe pins that moved since the last release:\n" + moved.joined(separator: "\n")
            let census = await tested(at: head, machine)
            if case .red(let checked, let detail) = census {
                throw .untested("census's \(Census.kind) check of \(checked) is red; nothing was built:\n\(detail)")
            }
            let branch = "release/\(commit.short)"
            if let tests {
                guard let gate = machine.gate else { throw .untested("this machine has no gate to run \(tests.file) on") }
                do throws(Cause) { try gate.publish(commit.id, as: branch) } catch { throw .untested("the pins were not pushed to \(branch) for their tests:\n\(error.text)") }
                machine.log("tests: \(tests.file) runs on \(commit.short) in branch \(branch), while the Linux build runs here")
            }
            defer { if tests != nil { machine.gate?.remove(branch) } }
            let compiling = machine.elapsed()
            do throws(Cause) { try machine.builder.build() } catch { throw .unbuilt(error.text + since) }
            machine.log("time: the Linux build took \(Self.seconds(machine.elapsed() - compiling)) s")
            if let tests, let gate = machine.gate {
                let waiting = machine.elapsed()
                var looks = 0
                while true {
                    switch gate.run(of: tests, at: commit.id) {
                    case .green(let address):
                        machine.log("tests: \(tests.file) is green on \(commit.short), the pins that ship: \(address)")
                        machine.log("time: the wait for the tests took \(Self.seconds(machine.elapsed() - waiting)) s, after the Linux build")

                    case .red(let address):
                        throw .untested("\(tests.file) is red on \(commit.short), the pins this release would ship: \(address)" + since)

                    case .waiting:
                        guard looks < Waits.tests else { throw .untested("\(tests.file) gave no result on \(commit.short) within \(Waits.tests) looks") }
                        looks += 1
                        await machine.pause(Waits.interval)
                        continue
                    }
                    break
                }
            } else if case .green(let checked, let at) = census {
                machine.log("tests: census's \(Census.kind) check of \(checked) is green (\(at)); they are not run again")
            } else {
                machine.log("tests: census holds no \(Census.kind) result of \(head) or a later head of main; they run once, after the build")
                let examining = machine.elapsed()
                let summary: [Swift.String]
                do throws(Cause) { summary = try machine.builder.test() } catch { throw .untested(error.text + since) }
                machine.log("time: the tests took \(Self.seconds(machine.elapsed() - examining)) s, after the Linux build")
                for line in summary { machine.log("tests: " + line) }
                machine.log("tested these pins on this machine with Swift \(toolchain.version): they are the ones built and shipped")
            }
            do throws(Cause) { try machine.registry.build(tag, tree: commit.tree) } catch { throw .unbuilt(error.text) }
        }

        func tested(at head: Swift.String, _ machine: Machine) async -> Census? {
            guard let repository = Census.repository(of: repository) else { return nil }
            let answer = await machine.web.ask(Census.question(repository))
            guard answer.status?.code == 200 else { return nil }
            return Census.answer(answer.body, at: head) { checked in machine.source.follows(checked, head) }
        }

        func start(_ digest: Swift.String, _ machine: Machine) async throws(Failure) -> Deployment {
            var said: [Swift.String] = []
            for attempt in 1...2 {
                let known = Swift.Set((Self.deployments(machine) ?? []).map(\.id))
                let handover: Handover
                do throws(Cause) { handover = try machine.host.deploy(digest) } catch { throw .refused(error.text) }
                said.append(handover.said)
                for _ in 0..<Waits.start {
                    if let deployment = Self.deployments(machine)?.last(where: { $0.commit == handover.commit && !known.contains($0.id) }) {
                        return deployment
                    }
                    await machine.pause(Waits.interval)
                }
                guard attempt == 1 else {
                    let words = said.map { $0.isEmpty ? "(nothing)" : $0 }.joined(separator: "\n--- the second handover:\n")
                    throw .unstarted(commit: handover.commit, said: words)
                }
                machine.log("the host started no deployment of \(handover.commit) in \(Waits.start) looks; handing it over once more")
            }
            throw .unstarted(commit: "", said: said.joined(separator: "\n"))
        }

        static func deployments(_ machine: Machine) -> [Deployment]? {
            do throws(Cause) { return try machine.host.deployments() } catch {
                machine.log("the host's deployments could not be read; looking again:\n\(error.text)")
                return nil
            }
        }

        static func newest(_ machine: Machine) -> Swift.String? {
            do throws(Cause) { return try machine.source.newest() } catch {
                machine.log("main's newest head could not be read; this release goes on:\n\(error.text)")
                return nil
            }
        }

        func record(_ commit: Commit, over head: Swift.String, _ machine: Machine) -> Bool {
            switch machine.source.record(commit.id, over: head) {
            case .recorded:
                machine.log("main records \(commit.short), the pins of what the host runs now")
                return true

            case .moved(let newer):
                machine.log("main moved to \(newer) since the fetch: the pins commit \(commit.short) is not on main; the next release resolves again")
                return false

            case .refused(let cause):
                machine.log("main refused the pins commit \(commit.short):\n\(cause.text)")
                return false
            }
        }

        func finish(_ deployment: Deployment, image: Swift.String, previous: Swift.String?, _ machine: Machine) async throws(Failure) {
            var state = deployment.state
            var looks = 0
            while state == .working, looks < Waits.deployment {
                await machine.pause(Waits.interval)
                looks += 1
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
            var asks = 1
            while answer.status?.code != 200, asks < Waits.health {
                await machine.pause(Waits.interval)
                answer = await machine.web.ask(Question(address: health))
                asks += 1
            }
            guard answer.status?.code == 200 else {
                let failure = answer.failure.isEmpty ? "" : " (\(answer.failure))"
                throw .unhealthy(image: image, previous: previous, answer: "\(answer.code)\(failure) after \(asks) asks")
            }
            machine.log("\(health) answers 200")
        }

        static func seconds(_ duration: Swift.Duration) -> Int64 { duration.components.seconds }
    }
#endif
