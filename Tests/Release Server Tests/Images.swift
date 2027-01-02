#if Server
    import Synchronization
    import Release_Server

    final class Images: Sendable {
        struct State: Sendable {
            var built: [Git.Object.ID: OCI.Distribution.Reference] = [:]
            var healthy: [OCI.Distribution.Reference] = []
        }

        // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
        let state = Mutex(State())

        var registry: Release.Server.Registry {
            .init(
                kept: { input in self.state.withLock { $0.built[input.commit] } },
                build: { input in self.state.withLock { $0.built[input.commit] = input.tag } },
                push: { input in input.tag },
                prune: { _ in },
                settle: { input in
                    let settled = [input.image] + (input.previous.map { [$0] } ?? [])
                    self.state.withLock { state in state.healthy = settled + state.healthy.filter { !settled.contains($0) } }
                },
                healthy: { _ in self.state.withLock(\.healthy) }
            )
        }
    }
#endif
