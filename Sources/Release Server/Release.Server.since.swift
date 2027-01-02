#if Server
    extension Release.Server {
        public func run(_ machine: Machine, _ mode: Mode = .normal, migrating named: [Migration] = []) async throws(Failure) -> Outcome {
            let ticket = machine.ticket()
            defer { if let ticket { machine.queue.give(back: ticket) } }
            do throws(Failure) {
                if let ticket { try await turn(ticket, mode, machine) }
                return try await release(ticket, mode, migrating: named, machine)
            } catch {
                try machine.current(ticket)
                throw error
            }
        }

        func turn(_ ticket: Cardinal, _ mode: Mode, _ machine: Machine) async throws(Failure) {
            var looks: Cardinal = 0
            while true {
                try machine.current(ticket)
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
                looks = looks.add.saturating(.one)
                await machine.pause(Waits.turn)
            }
        }

        func release(_ ticket: Cardinal?, _ mode: Mode, migrating named: [Migration], _ machine: Machine) async throws(Failure) -> Outcome {
            let began = machine.elapsed()
            var mark = began
            func took(_ step: Swift.String) {
                let now = machine.elapsed()
                machine.log("time: \(step) took \(Self.time(from: mark, to: now))")
                mark = now
            }
            if mode.founder {
                machine.log(
                    "founder mode, which only Coen orders. Skipped: the update of this command, the wait for an older release that is not deploying yet, the look at the servers this one depends on and the image's check"
                )
            }

            let checkout: Checkout
            do throws(Cause) { checkout = try machine.source.prepare() } catch { throw .unfetched(error.text) }
            for line in checkout.lines { machine.log(line) }
            took("the fetch")
            if let commit = mode.named { try admit(commit, over: checkout.head, mode, machine) }
            if !mode.founder { try await ready(machine) }

            let running = machine.registry.healthy().first ?? machine.host.running()
            let (commit, moved) = try chosen(checkout, ticket, mode, running, machine)
            took("the update")
            let head = mode.named == nil ? checkout.head : nil

            async let copying = copied(machine)
            var proving = false
            let tag: OCI.Distribution.Reference
            let proof: Proof?
            do throws(Failure) {
                tag = try await imaged(commit, moved, over: checkout.head, mode, machine)
                mark = machine.elapsed()
                if !required.isEmpty {
                    try machine.current(ticket)
                    try await prove(moved, machine)
                    took("the required tests")
                }
                if let check, !mode.founder {
                    try await check.run(tag, after: running, platform: platform, name: product.underlying, replaying: subject(commit), machine)
                    took("the check")
                }
                try machine.current(ticket)
                let copy = await copying
                mark = machine.elapsed()
                try machine.current(ticket)
                do throws(Failure) {
                    let copy = try copy.get()
                    proving = true
                    proof = try secure(commit, tag, migrating: named, copy, machine)
                } catch {
                    guard mode == .dry else { throw error }
                    throw .stopped("\(tag) was built and checked. A release of it would be refused: \(error.reason)")
                }
            } catch {
                if !proving, case .success(let copy?) = await copying { drop(copy, machine) }
                throw error
            }
            if proof != nil { took("the proof of the restore") }

            if mode == .dry {
                throw .stopped("\(tag) was built and checked, and is not pushed, as asked; the commit \(commit.short) is not recorded")
            }
            try machine.current(ticket)
            let image = try await push(tag, again: Self.again(commit, mode, moved), machine)
            machine.log("image \(image)")
            took("the push")
            do throws(Cause) { try machine.ledger.keep(image, commit: commit.id) } catch {
                machine.log("the commit of \(image) was not noted, so a named release over it needs `back`:\n\(error.text)")
            }

            if let proof {
                try fresh(proof.backup, machine)
                try hold(proof, machine)
                machine.log("the backup is \((machine.now() - proof.backup.made).components.seconds) s old at the deployment")
            }
            let deployment = try await start(image, ticket, machine)
            try await finish(deployment, image: image, previous: running, ticket, machine)
            took("the deployment")
            try await confirm(image, previous: running, commit: commit, over: head, ticket, machine)
            took("the health check")

            let recorded = await record(commit, over: head, by: .own(own), saying: "the pins of what the host runs now", machine)
            do throws(Cause) { try machine.registry.settle(previous: running == image ? nil : running, healthy: image) } catch {
                machine.log("the image could not be marked as healthy for a rollback:\n\(error.text)")
            }
            machine.registry.prune(keeping: Self.kept)
            machine.log("time: the release took \(Self.time(from: began, to: machine.elapsed()))")
            machine.log("released \(commit.id) as \(image); before it: \(running.map { "\($0)" } ?? "nothing")")
            if !mode.held.isEmpty { machine.log("WARNING, as ordered: the newest \(Self.names(mode.held)) is not in this release") }
            publish(from: image, machine)
            return Outcome(commit: commit.id, image: image, previous: running, pins: recorded, held: mode.held)
        }

        func subject(_ commit: Commit) -> Replay.Subject? {
            let segments = repository.path.filter { !$0.isEmpty }
            guard segments.count == 2, let last = segments.last else { return nil }
            let name = last.hasSuffix(".git") ? Swift.String(last.dropLast(4)) : Swift.String(last)
            do throws(IETF.RFC.`3986`.URI.Path.Error) {
                return .init(repository: try .init(segments: [segments[0], name], root: .unrooted), commit: commit.id)
            } catch {
                return nil
            }
        }

        func ready(_ machine: Machine) async throws(Failure) {
            var unmet: [Swift.String] = []
            for dependency in after {
                if let reason = await dependency.unmet(machine) { unmet.append(reason) }
            }
            guard unmet.isEmpty else { throw .premature(unmet.joined(separator: "\n")) }
        }

        func admit(_ named: Git.Object.ID, over head: Git.Object.ID, _ mode: Mode, _ machine: Machine) throws(Failure) {
            guard machine.source.contains(named, in: head) else {
                throw .unreleasable("\(named) is not on main of \(repository): push it to main first")
            }
            guard let resolved = machine.source.resolved(at: named), !Pin.pins(in: resolved).isEmpty else {
                throw .unreleasable("\(named) records no package list, so it cannot be released as it is")
            }
            guard case .at = mode, let image = machine.host.running() ?? machine.registry.healthy().first else { return }
            guard let live = machine.ledger.commit(of: image) else {
                throw .unreleasable(
                    "this machine does not know the commit of the live image \(image), so it cannot tell whether \(named) is older: to release it anyway, give the order: back \(named)"
                )
            }
            guard machine.source.contains(live, in: named) else {
                throw .unreleasable("\(named) is older than the live commit \(live), which it does not contain: to go back to it, give the order: back \(named)")
            }
        }

        func chosen(
            _ checkout: Checkout,
            _ ticket: Cardinal?,
            _ mode: Mode,
            _ running: OCI.Distribution.Reference?,
            _ machine: Machine
        ) throws(Failure) -> (commit: Commit, moved: [Swift.String]) {
            let state = "(running: \(running.map { "\($0)" } ?? "nothing"))"
            if let named = mode.named {
                try machine.current(ticket)
                do throws(Cause) { try machine.source.checkout(named) } catch { throw .unfetched(error.text) }
                machine.log("release \(named), as named, with the package list it records \(state)")
                return (Commit(id: named), [])
            }
            let before = machine.source.resolved(at: checkout.head).map(Pin.pins(in:)) ?? []
            try known(mode, before)
            let route = route(keeping: before, mode)
            try machine.current(ticket)
            var pins = before
            let commit: Commit
            do throws(Cause) {
                if route != .pinned { pins = try machine.builder.resolve(only: route.only) }
                commit = try machine.source.commit(route.message)
            } catch {
                throw .unresolved(error.text + advice(error.text, mode, before))
            }
            machine.log("release \(commit.id) with \(route.released) \(state)")
            return (commit, Pin.moved(from: before, to: pins))
        }

        func made(
            _ checkout: Checkout,
            _ ticket: Cardinal?,
            _ mode: Mode,
            _ running: OCI.Distribution.Reference?,
            _ machine: Machine
        ) async throws(Failure) -> (commit: Commit, tag: OCI.Distribution.Reference) {
            let (commit, moved) = try chosen(checkout, ticket, mode, running, machine)
            return (commit, try await imaged(commit, moved, over: checkout.head, mode, machine))
        }

        func imaged(
            _ commit: Commit,
            _ moved: [Swift.String],
            over head: Git.Object.ID,
            _ mode: Mode,
            _ machine: Machine
        ) async throws(Failure) -> OCI.Distribution.Reference {
            if let kept = machine.registry.kept(commit: commit.id) {
                machine.log("\(kept) was built from this commit \(commit.short); it is not built again")
                return kept
            }
            do throws(Cause) { try await build(machine, resolving: true) } catch {
                let before = machine.source.resolved(at: head).map(Pin.pins(in:)) ?? []
                throw .unbuilt(Self.since(moved) + error.text + advice(error.text, mode, before))
            }
            let began = machine.elapsed()
            let tag = try packaged(commit, machine)
            machine.log("time: the image took \(Self.time(from: began, to: machine.elapsed()))")
            return tag
        }

        func packaged(_ commit: Commit, _ machine: Machine) throws(Failure) -> OCI.Distribution.Reference {
            let tag = try tagged(commit.short)
            do throws(Cause) { try machine.registry.build(tag, commit: commit.id) } catch { throw .unpackaged(error.text) }
            return tag
        }

        func tagged(_ text: Swift.String) throws(Failure) -> OCI.Distribution.Reference {
            do throws(OCI.Distribution.Tag.Error) {
                return OCI.Distribution.Reference(registry: image.registry, name: image.name, tag: try .init(text))
            } catch {
                throw .unpackaged("\(text) is no image tag")
            }
        }

        static func since(_ moved: [Swift.String]) -> Swift.String {
            moved.isEmpty ? "" : "The pins that moved since the last release:\n" + moved.joined(separator: "\n") + "\n"
        }

        package static func names(_ identities: [Package.Resolution.Reference.Identity]) -> Swift.String {
            identities.map(\.underlying).joined(separator: ", ")
        }

        func route(keeping before: [Pin], _ mode: Mode) -> Route {
            if case .founder(let newest) = mode { return newest.isEmpty ? .pinned : .own(newest) }
            if before.isEmpty { return .all }
            let moving = own.filter { !mode.held.contains($0) }
            return moving.isEmpty ? .pinned : .own(moving)
        }

        static func again(_ commit: Commit, _ mode: Mode, _ moved: [Swift.String]) -> Swift.String? {
            guard mode.named != nil || moved.isEmpty else { return nil }
            let unless = mode.named == nil ? ", unless main or the pins have moved since" : ""
            return "The image of \(commit.short) is built: give the same order again, and it is pushed without a new build\(unless)"
        }

        func push(_ tag: OCI.Distribution.Reference, again: Swift.String?, _ machine: Machine) async throws(Failure) -> OCI.Distribution.Reference {
            var attempt: Cardinal = 1
            while true {
                do throws(Cause) { return try machine.registry.push(tag) } catch {
                    let said = error.text.lowercased()
                    guard !said.contains("unauthorized") else { throw .unpushed(error.text) }
                    let denied = said.contains("denied")
                    guard attempt < Waits.pushes else {
                        guard denied else { throw .unpushed(error.text) }
                        let advice = again.map { "\n\($0)" } ?? ""
                        throw .unpushed("\(error.text)\nthe push was tried \(attempt) times, and the registry refused the last one\(advice)")
                    }
                    let what = denied ? "the registry refused the push of \(tag); it is tried" : "the push of \(tag) failed; trying"
                    machine.log("\(what) again after \(Self.seconds(Waits.interval)) s:\n\(error.text)")
                    await machine.pause(Waits.interval)
                    attempt = attempt.add.saturating(.one)
                }
            }
        }

        func known(_ mode: Mode, _ before: [Pin]) throws(Failure) {
            let foreign = mode.held.filter { !own.contains($0) }
            guard foreign.isEmpty else {
                throw .unresolved("\(Self.names(foreign)) is not one of the server's own packages, which are \(Self.names(own)); a release moves no other")
            }
            guard mode.held.isEmpty || !before.isEmpty else { throw .unresolved("main holds no pins yet, so no package can stay at them") }
        }

        func advice(_ said: Swift.String, _ mode: Mode, _ before: [Pin]) -> Swift.String {
            guard !mode.founder, mode.named == nil else { return "" }
            let blamed = own.filter { Self.blames($0, in: said) }
            var broken = blamed.filter { !mode.held.contains($0) }
            if broken.isEmpty, let last = blamed.last { broken = own.prefix { $0 != last }.filter { !mode.held.contains($0) } }
            let old = before.map(\.identity).filter { !own.contains($0) && Self.lacks($0, in: said) }
            guard !broken.isEmpty || !old.isEmpty else { return "" }
            var lines = ["\nThe release stopped, and nothing was deployed."]
            if !old.isEmpty {
                lines.append("A release leaves \(Self.names(old)) at what main holds, which may be too old. To move every package to its latest, give the order: update")
            }
            guard !broken.isEmpty else { return lines.joined(separator: " ") }
            let held = own.filter { mode.held.contains($0) || broken.contains($0) }.map(\.underlying).joined(separator: " ")
            lines.append("To release everything else and keep these at what main holds, give the order: without \(held)")
            return lines.joined(separator: " ")
        }

        static func lacks(_ identity: Package.Resolution.Reference.Identity, in said: Swift.String) -> Swift.Bool {
            let name = identity.underlying.lowercased()
            return said.lowercased().split(separator: "\n").contains { line in
                guard let error = line.firstRange(of: "error:") else { return false }
                return line[..<error.lowerBound].contains("/checkouts/\(name)/")
                    || line[error.upperBound...].contains("not declared by package '\(name)'")
                    || line[error.upperBound...].contains("not found in package '\(name)'")
            }
        }

        static func blames(_ identity: Package.Resolution.Reference.Identity, in said: Swift.String) -> Swift.Bool {
            let name = identity.underlying.lowercased()
            return said.lowercased().split(separator: "\n").contains { line in
                guard let error = line.firstRange(of: "error:") else { return false }
                return line[..<error.lowerBound].contains("/checkouts/\(name)/")
                    || line[error.upperBound...].contains("enabled by package '\(name)'")
                    || line[error.upperBound...].contains("required by package '\(name)'")
            }
        }

        func record(_ commit: Commit, over head: Git.Object.ID?, by route: Route, saying what: Swift.String, _ machine: Machine) async -> Outcome.Pins {
            guard let head else {
                machine.log("main holds \(commit.short) already; there is nothing to record")
                return .recorded
            }
            var target = (commit: commit, head: head, pins: Outcome.Pins.recorded)
            var tries: Cardinal = 1
            while true {
                switch machine.source.record(target.commit.id, over: target.head) {
                case .recorded:
                    switch target.pins {
                    case .recorded: machine.log("main records \(target.commit.short), \(what)")
                    case .unrecorded: machine.log("main holds \(commit.short) in its history, at \(target.commit.short), and keeps its own pins")
                    }
                    return target.pins

                case .moved(let newer):
                    guard tries < Waits.records, let carried = await carried(commit, from: head, by: route, machine) else {
                        machine.log("main moved to \(Self.abbreviated(newer)) since the fetch: the pins commit \(commit.short) is not on main, and the next release starts from the pins main holds")
                        return .unrecorded
                    }
                    target = carried
                    tries = tries.add.saturating(.one)

                case .refused(let cause):
                    machine.log("main refused the pins commit \(commit.short):\n\(cause.text)")
                    return .unrecorded
                }
            }
        }

        private func carried(
            _ commit: Commit,
            from head: Git.Object.ID,
            by route: Route,
            _ machine: Machine
        ) async -> (commit: Commit, head: Git.Object.ID, pins: Outcome.Pins)? {
            let carried: Commit
            let checkout: Checkout
            let pins: Outcome.Pins
            do throws(Cause) {
                checkout = try machine.source.prepare()
                pins = machine.source.resolved(at: checkout.head) == machine.source.resolved(at: head) ? .recorded : .unrecorded
                if pins == .unrecorded {
                    machine.log("main's own pins changed in \(Self.abbreviated(checkout.head)), so these do not replace them")
                    guard route != .all else { return nil }
                }
                try machine.source.join(commit.id, to: checkout.head)
                if pins == .recorded { try machine.source.place(commit.id) }
                carried = try machine.source.commit(route.message)
                machine.log("main moved to \(Self.abbreviated(checkout.head)); \(carried.short) merges \(commit.short) into it")
                if route == .all {
                    try await build(machine, resolving: true)
                }
            } catch {
                machine.log("\(commit.short) could not be merged into the newer main:\n\(error.text)")
                return nil
            }
            guard route == .all else { return (carried, checkout.head, pins) }
            guard machine.source.manifest(at: checkout.head) != machine.source.manifest(at: head) else {
                machine.log("\(carried.short) builds; the tests ran on \(commit.short) and not again, because Package.swift is the same")
                return (carried, checkout.head, pins)
            }
            do throws(Failure) { try await test([], machine) } catch {
                machine.log("Package.swift changed on the newer main, and the tests do not pass on \(carried.short):\n\(error.reason)")
                return nil
            }
            machine.log("Package.swift changed on the newer main, so the tests ran again, on \(carried.short), and pass")
            return (carried, checkout.head, pins)
        }

        func preserve(_ commit: Commit, _ machine: Machine) -> Swift.Bool {
            var tries: Cardinal = 0
            while tries < Waits.records {
                tries = tries.add.saturating(.one)
                do throws(Cause) {
                    let checkout = try machine.source.prepare()
                    if machine.source.contains(commit.id, in: checkout.head) { return true }
                    try machine.source.join(commit.id, to: checkout.head)
                    let merged = try machine.source.commit(Self.resolution)
                    switch machine.source.record(merged.id, over: checkout.head) {
                    case .recorded: return true
                    case .moved(let newer): machine.log("main moved to \(Self.abbreviated(newer)); merging \(commit.short) again")

                    case .refused(let cause):
                        machine.log("main refused the merge of \(commit.short):\n\(cause.text)")
                        return false
                    }
                } catch {
                    machine.log("\(commit.short) could not be kept on main:\n\(error.text)")
                    return false
                }
            }
            return false
        }

        static func time(from start: Swift.Duration, to end: Swift.Duration) -> Swift.String {
            let spent = end.attoseconds.subtractingReportingOverflow(start.attoseconds)
            return spent.overflow ? "longer than can be counted" : "\(seconds(.init(attoseconds: spent.partialValue))) s"
        }

        static func seconds(_ duration: Swift.Duration) -> Int128 { duration.attoseconds / 1_000_000_000_000_000_000 }
    }
#endif
