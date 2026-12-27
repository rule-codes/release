#if Server
    extension Release.Server {
        func start(_ image: OCI.Distribution.Reference, _ ticket: Cardinal?, _ machine: Machine) async throws(Failure) -> Deployment {
            if let ticket {
                let moved =
                    machine.queue.move(ticket, from: .building, to: .handing)
                    || machine.queue.move(ticket, from: .following, to: .handing)
                guard moved else { throw .replaced("a rollback or a founder release that was started after it") }
            }
            defer { if let ticket { _ = machine.queue.move(ticket, from: .handing, to: .following) } }
            var said: [Swift.String] = []
            var handed: Git.Object.ID?
            for attempt in 1...2 {
                let known = Swift.Set((Self.deployments(machine) ?? []).map(\.id.underlying))
                let handover: Handover
                do throws(Cause) { handover = try machine.host.deploy(image) } catch { throw .refused(error.text) }
                handed = handover.commit
                said.append(handover.said)
                var looks: Cardinal = 0
                while looks < Waits.start {
                    if let deployment = Self.deployments(machine)?.last(where: { $0.commit == handover.commit && !known.contains($0.id.underlying) }) {
                        machine.log("the host started deployment \(deployment.id) of \(image)")
                        return deployment
                    }
                    await machine.pause(Waits.interval)
                    looks = looks.add.saturating(.one)
                }
                if attempt == 1 {
                    machine.log("the host started no deployment of \(Self.abbreviated(handover.commit)) in \(Waits.start) looks; handing it over once more")
                }
            }
            throw .unstarted(commit: handed, said: said.map { $0.isEmpty ? "(nothing)" : $0 }.joined(separator: "\n--- the second handover:\n"))
        }

        static func deployments(_ machine: Machine) -> [Deployment]? {
            do throws(Cause) { return try machine.host.deployments() } catch {
                machine.log("the host's deployments could not be read; looking again:\n\(error.text)")
                return nil
            }
        }

        func finish(
            _ deployment: Deployment,
            image: OCI.Distribution.Reference,
            previous: OCI.Distribution.Reference?,
            _ ticket: Cardinal?,
            _ machine: Machine
        ) async throws(Failure) {
            var state = deployment.state
            var looks: Cardinal = 0
            while state == .working, looks < Waits.deployment {
                await machine.pause(Waits.interval)
                try machine.current(ticket)
                looks = looks.add.saturating(.one)
                if let now = Self.deployments(machine)?.last(where: { $0.id == deployment.id }) { state = now.state }
            }
            switch state {
            case .running: return
            case .failed(let name): throw .undeployed(deployment: deployment.id, state: name, image: image, previous: previous)
            case .working: throw .undeployed(deployment: deployment.id, state: "still deploying after \(Waits.deployment) looks", image: image, previous: previous)
            }
        }

        func wrong(_ ticket: Cardinal?, _ machine: Machine) async throws(Failure) -> [Swift.String] {
            var answer = await machine.web.ask(Question(address: health))
            var asks: Cardinal = 1
            while answer.status?.code != 200, asks < Waits.health {
                await machine.pause(Waits.interval)
                try machine.current(ticket)
                answer = await machine.web.ask(Question(address: health))
                asks = asks.add.saturating(.one)
            }
            guard answer.status?.code == 200 else {
                return ["\(health) answers \(answer.code)\(answer.failure.isEmpty ? "" : " (\(answer.failure))"), not 200, after \(asks) asks"]
            }
            machine.log("\(health) answers 200")
            var wrong: [Swift.String] = []
            for request in live {
                if let failure = await unanswered(request, machine) { wrong.append(failure) }
            }
            return wrong
        }

        func confirm(
            _ image: OCI.Distribution.Reference,
            previous: OCI.Distribution.Reference?,
            commit: Commit,
            over head: Git.Object.ID?,
            _ ticket: Cardinal?,
            _ machine: Machine
        ) async throws(Failure) {
            let wrong = try await wrong(ticket, machine)
            guard !wrong.isEmpty else { return }
            let said = wrong.joined(separator: "\n")
            guard let previous, previous != image else {
                _ = await record(commit, over: head, by: .own(own), saying: "the pins of what may still run", machine)
                throw .unanswered("\(said)\nno other healthy image is known, so \(image) stays deployed, and main records its pins")
            }
            machine.log("\(said)\nputting back \(previous), which ran before; the database is not restored")
            do throws(Failure) {
                let deployment = try await start(previous, ticket, machine)
                try await finish(deployment, image: previous, previous: image, ticket, machine)
                let still = try await self.wrong(ticket, machine)
                guard still.isEmpty else { throw .unanswered(still.joined(separator: "\n")) }
            } catch {
                try machine.current(ticket)
                _ = await record(commit, over: head, by: .own(own), saying: "the pins of what may still run", machine)
                throw .unanswered("\(said)\nputting back \(previous) failed, so \(image) may still run, and main records its pins:\n\(error.reason)")
            }
            throw .unanswered("\(said)\nthe image before, \(previous), runs again and answers; main does not record the pins of \(image)")
        }

        func unanswered(_ request: Check.Request, _ machine: Machine) async -> Swift.String? {
            let question: Question
            do throws(IETF.RFC.`3986`.Error) { question = try request.question(under: health) } catch {
                return "\(request.name) under \(health) is no address: \(error)"
            }
            var answer = await machine.web.ask(question)
            var asks: Cardinal = 1
            while answer.status?.code != request.status.code, asks < Waits.answers {
                await machine.pause(Waits.interval)
                answer = await machine.web.ask(question)
                asks = asks.add.saturating(.one)
            }
            guard answer.status?.code == request.status.code else {
                let body = Swift.String((answer.body.isEmpty ? answer.failure : answer.body).trimming(where: \.isWhitespace))
                return "\(question.address) (\(request.name)) answers \(answer.code), not \(request.status.code), after \(asks) asks" + (body.isEmpty ? "" : ": \(body.prefix(200))")
            }
            machine.log("\(question.address) (\(request.name)) answers \(answer.code)")
            return nil
        }
    }
#endif
