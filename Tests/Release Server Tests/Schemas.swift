#if Server
    import Synchronization
    import Release_Server

    final class Schemas: Sendable {
        // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
        let frozen: Mutex<[ISO.`9075`.`2`.Identifier: Swift.Bool]>

        init(_ names: [ISO.`9075`.`2`.Identifier]) { frozen = Mutex(Swift.Dictionary(uniqueKeysWithValues: names.map { ($0, false) })) }

        func set(_ schema: ISO.`9075`.`2`.Identifier, frozen: Swift.Bool) throws(Release.Server.Cause) {
            let known = self.frozen.withLock { state in state.updateValue(frozen, forKey: schema) != nil }
            guard known else { throw .init("no such schema") }
        }

        var mover: Release.Server.Mover {
            .init(
                standing: { input in
                    self.frozen.withLock { $0[input.schema] }.map { .init(tables: 2, frozen: $0 ? 2 : 0, marked: $0) }
                },
                freeze: { input throws(Release.Server.Cause) in try self.set(input.schema, frozen: true) },
                thaw: { input throws(Release.Server.Cause) in try self.set(input.schema, frozen: false) },
                carry: { _ in [] },
                rename: { input in
                    self.frozen.withLock { state in state[input.name] = state.removeValue(forKey: input.schema) }
                    return []
                },
                contents: { input throws(Release.Server.Cause) in
                    guard self.frozen.withLock({ $0[input.schema] }) != nil else { throw .init("no such schema") }
                    return .init([.init(kind: .table, name: "people", value: "3 rows")])
                }
            )
        }
    }
#endif
