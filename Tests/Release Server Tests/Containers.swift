#if Server
    import Synchronization
    import Release_Server

    final class Containers: Sendable {
        // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
        let running = Mutex<Swift.Set<Release.Server.Engine.Name>>([])

        var engine: Release.Server.Engine {
            .init(
                network: { _ in },
                start: { input throws(Release.Server.Cause) in
                    guard self.running.withLock({ $0.insert(input.container.name).inserted }) else { throw .init("the name is in use") }
                },
                execute: { input throws(Release.Server.Cause) in
                    guard self.running.withLock({ $0.contains(input.container) }) else { throw .init("no such container") }
                    return input.arguments.joined(separator: " ")
                },
                run: { _ in "" },
                address: { _ in nil },
                state: { input in self.running.withLock { $0.contains(input.container) } ? .running : .stopped },
                log: { _ in "" },
                remove: { input in self.running.withLock { $0.subtract(input.containers) } }
            )
        }
    }
#endif
