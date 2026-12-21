#if Server
    extension Release.Server {
        public func run(_ machine: Machine, _ mode: Mode = .normal) async throws(Failure) -> Outcome {
            let ticket = machine.queue.take()
            if ticket == nil {
                machine.log("no ticket could be taken in the release queue; this release does not wait for others")
            }
            defer { if let ticket { machine.queue.give(back: ticket) } }
            do throws(Failure) {
                if let ticket { try await turn(ticket, mode, machine) }
                return try await release(ticket, mode, machine)
            } catch {
                try Self.current(ticket, machine)
                throw error
            }
        }

        func turn(_ ticket: Cardinal, _ mode: Mode, _ machine: Machine) async throws(Failure) {
            var looks: Cardinal = 0
            while true {
                try Self.current(ticket, machine)
                let older = machine.queue.others(than: ticket).filter { $0.number < ticket }
                guard !older.isEmpty else { return }
                if looks == 0 {
                    machine.log("an older release of this product runs (process \(older.map { $0.process.map { "\($0)" } ?? "unknown" }.joined(separator: ", ")))")
                }
                if mode.founder {
                    for other in older where other.phase == .building || other.phase == .stopped {
                        if other.phase == .building {
                            guard machine.queue.move(other.number, from: .building, to: .stopped) else { continue }
                            machine.log("ended release \(other.number), which was still resolving, building or checking")
                        }
                        machine.queue.end(other, whole: looks >= Waits.polite)
                    }
                    if looks >= Waits.ending, let stuck = older.first(where: { $0.phase == .stopped }) {
                        throw .unended("release \(stuck.number), process \(stuck.process.map { "\($0)" } ?? "unknown"), still runs and holds the clone")
                    }
                }
                looks += .one
                await machine.pause(Waits.turn)
            }
        }

        static func current(_ ticket: Cardinal?, _ machine: Machine) throws(Failure) {
            guard let ticket, machine.queue.stopped(ticket) else { return }
            throw .replaced("a rollback or a founder release that was started after it")
        }

        func release(_ ticket: Cardinal?, _ mode: Mode, _ machine: Machine) async throws(Failure) -> Outcome {
            let began = machine.elapsed()
            var mark = began
            func took(_ step: Swift.String) {
                let now = machine.elapsed()
                machine.log("time: \(step) took \(Self.seconds(now - mark)) s")
                mark = now
            }
            if mode.founder {
                machine.log(
                    "founder mode, which only Coen orders. Skipped: the update of this command, the wait for an older release that is not deploying yet, the look at the servers this one depends on, the image's check, and the second try with every package at its latest"
                )
            }

            let checkout: Checkout
            do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
            for path in checkout.discarded { machine.log("discarded a local change in the clone: \(path)") }
            took("the fetch")
            if !mode.founder { try await ready(machine) }

            let running = machine.registry.healthy().first ?? machine.host.running()
            let (commit, tag) = try await made(checkout, ticket, mode, running, machine, took)

            if let check {
                let migrations: Check.Migrations
                do throws(Failure) {
                    migrations = try await check.run(tag, after: running, platform: platform, name: product.underlying, asking: !mode.founder, machine)
                } catch {
                    guard mode.founder else { throw error }
                    migrations = .unknown(error.reason)
                }
                machine.log(migrations.said)
                took(mode.founder ? "the look for new migrations" : "the check")
            } else {
                machine.log(Check.Migrations.unknown("the server names no check").said)
            }

            if mode == .dry {
                throw .stopped("\(tag) was built and checked, and is not pushed, as asked; the commit \(commit.short) is not recorded")
            }
            try Self.current(ticket, machine)
            let image = try await push(tag, machine)
            machine.log("image \(image)")
            took("the push")

            let deployment = try await start(image, ticket, machine)
            try await finish(deployment, image: image, previous: running, ticket, machine)
            took("the deployment")
            try await confirm(image, previous: running, commit: commit, over: checkout.head, ticket, machine)
            took("the health check")

            let recorded = record(commit, over: checkout.head, machine)
            do throws(Cause) { try machine.registry.settle(previous: running == image ? nil : running, healthy: image) } catch {
                machine.log("the image could not be marked as healthy for a rollback:\n\(error.text)")
            }
            machine.registry.prune(keeping: Self.kept)
            machine.log("time: the release took \(Self.seconds(machine.elapsed() - began)) s")
            machine.log("released \(commit.id) as \(image); before it: \(running.map { "\($0)" } ?? "nothing")")
            return Outcome(commit: commit.id, image: image, previous: running, pins: recorded)
        }

        func ready(_ machine: Machine) async throws(Failure) {
            var unmet: [Swift.String] = []
            for dependency in after {
                if let reason = await dependency.unmet(machine) { unmet.append(reason) }
            }
            guard unmet.isEmpty else { throw .premature(unmet.joined(separator: "\n")) }
        }

        func made(
            _ checkout: Checkout,
            _ ticket: Cardinal?,
            _ mode: Mode,
            _ running: OCI.Distribution.Reference?,
            _ machine: Machine,
            _ took: (Swift.String) -> Void
        ) async throws(Failure) -> (commit: Commit, tag: OCI.Distribution.Reference) {
            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []
            let routes = routes(keeping: before, mode, machine)
            for (index, route) in routes.enumerated() {
                let next = index + 1 < routes.count ? routes[index + 1] : nil
                try Self.current(ticket, machine)
                do throws(Failure) {
                    return try made(route, keeping: before, running, machine, took)
                } catch {
                    try Self.current(ticket, machine)
                    guard let next, error.falls else { throw error }
                    machine.log("\(error.reason)\nso the release tries \(next.released)")
                }
            }
            throw .unresolved("no route of the release was tried")
        }

        func made(
            _ route: Route,
            keeping before: [Pin],
            _ running: OCI.Distribution.Reference?,
            _ machine: Machine,
            _ took: (Swift.String) -> Void
        ) throws(Failure) -> (commit: Commit, tag: OCI.Distribution.Reference) {
            var pins = before
            let commit: Commit
            do throws(Cause) {
                if route != .pinned { pins = try machine.builder.resolve(only: route.only) }
                commit = try machine.source.commit(route.only.isEmpty ? Self.resolution : Self.owned)
            } catch { throw .unresolved(error.text) }
            let moved = Pin.moved(from: before, to: pins)
            machine.log("release \(commit.id) with \(route.released) (running: \(running.map { "\($0)" } ?? "nothing"))")
            took("the update")

            if let kept = machine.registry.kept(tree: commit.tree) {
                machine.log("\(kept) was built from this tree \(commit.tree); it is not built again")
                return (commit, kept)
            }
            let tag: OCI.Distribution.Reference
            do throws(OCI.Distribution.Tag.Error) {
                tag = OCI.Distribution.Reference(registry: image.registry, name: image.name, tag: try .init(commit.short))
            } catch {
                throw .unpackaged("\(commit.short) is no image tag: \(error)")
            }
            do throws(Cause) { try machine.builder.build() } catch {
                let since = moved.isEmpty ? "" : "The pins that moved since the last release:\n" + moved.joined(separator: "\n") + "\n"
                throw .unbuilt(since + error.text)
            }
            took("the Linux build")
            do throws(Cause) { try machine.registry.build(tag, tree: commit.tree) } catch { throw .unpackaged(error.text) }
            took("the image")
            return (commit, tag)
        }

        static func names(_ identities: [Package.Resolution.Reference.Identity]) -> Swift.String {
            identities.map(\.underlying).joined(separator: ", ")
        }

        func routes(keeping before: [Pin], _ mode: Mode, _ machine: Machine) -> [Route] {
            if case .founder(let newest) = mode { return [newest.isEmpty ? .pinned : .own(newest)] }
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

        static func seconds(_ duration: Swift.Duration) -> Int64 { duration.components.seconds }
    }
#endif
