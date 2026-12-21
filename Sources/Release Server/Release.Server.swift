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
