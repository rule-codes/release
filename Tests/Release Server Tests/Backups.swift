#if Server
    import Synchronization
    import Time
    import Release_Server

    final class Backups: Sendable {
        struct State: Sendable {
            var made: [Release.Server.Backup] = []
            var held: [Release.Server.Backup: [Release.Server.Migration]] = [:]
            var scratches: [Release.Server.Scratch] = []
        }

        // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
        let state = Mutex(State())

        func read(_ scratch: Release.Server.Scratch) throws(Release.Server.Cause) {
            guard state.withLock({ $0.scratches.contains(scratch) }) else { throw .init("no such database") }
        }

        var vault: Release.Server.Vault {
            .init(
                dump: { _ in
                    self.state.withLock { state in
                        let made = Time.Instant(secondsSinceUnixEpoch: Swift.Int64(state.made.count))
                        let backup = Release.Server.Backup(file: "/backup/product.dump", made: made)
                        state.made.append(backup)
                        return backup
                    }
                },
                newest: { _ in self.state.withLock(\.made.last) },
                restore: { _ in
                    let scratch = Release.Server.Scratch(name: .init("copy"), address: World.uri("postgres://me@db.example/copy"))
                    self.state.withLock { $0.scratches.append(scratch) }
                    return scratch
                },
                migrations: { input throws(Release.Server.Cause) in
                    try self.read(input.scratch)
                    return [.init("Version 1")]
                },
                objects: { input throws(Release.Server.Cause) in
                    try self.read(input.scratch)
                    return ["app.people"]
                },
                drop: { input in self.state.withLock { state in state.scratches.removeAll { $0 == input.scratch } } },
                record: { _ in },
                hold: { input in self.state.withLock { $0.held[input.backup] = input.migrations } },
                retained: { _ in
                    self.state.withLock { state in state.made.map { .init(backup: $0, newest: $0 == state.made.last, migrations: state.held[$0]) } }
                }
            )
        }
    }
#endif
