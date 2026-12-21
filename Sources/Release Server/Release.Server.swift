#if Server
    extension Release {
        public struct Server: Sendable, Equatable {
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

            public let live: [Check.Request]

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
                live: [Check.Request] = []
            ) {
                self.after = after
                self.live = live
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

        public static let day: Swift.Duration = .seconds(24 * 60 * 60)
    }
#endif

#if Server
    extension Release.Server {
        func confirm(
            _ image: OCI.Distribution.Reference,
            previous: OCI.Distribution.Reference?,
            commit: Commit,
            over head: Git.Object.ID,
            _ machine: Machine
        ) async throws(Failure) {
            var wrong: [Swift.String] = []
            for request in live {
                if let failure = await unanswered(request, machine) { wrong.append(failure) }
            }
            guard !wrong.isEmpty else { return }
            let said = wrong.joined(separator: "\n")
            guard let previous else {
                _ = record(commit, over: head, machine)
                throw .unanswered("\(said)\nnothing ran before \(image), so it stays deployed, and main records its pins")
            }
            machine.log("\(said)\nputting back \(previous), which ran before")
            do throws(Failure) {
                let deployment = try await start(previous, machine)
                machine.log("the host started deployment \(deployment.id) of \(previous)")
                try await finish(deployment, image: previous, previous: image, machine)
            } catch {
                _ = record(commit, over: head, machine)
                throw .unanswered("\(said)\nputting back \(previous) failed, so \(image) may still run, and main records its pins:\n\(error.reason)")
            }
            throw .unanswered("\(said)\nthe previous release \(previous) runs again and is healthy; main does not record the pins of \(image)")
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
                asks += .one
            }
            guard answer.status?.code == request.status.code else {
                let body = Release.trimmed(answer.body.isEmpty ? answer.failure : answer.body)
                return "\(question.address) (\(request.name)) answers \(answer.code), not \(request.status.code), after \(asks) asks" + (body.isEmpty ? "" : ": \(body.prefix(200))")
            }
            machine.log("\(question.address) (\(request.name)) answers \(answer.code)")
            return nil
        }
    }
#endif
