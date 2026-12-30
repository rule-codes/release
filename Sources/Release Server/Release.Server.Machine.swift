#if Server
    import Product_Macro
    public import Time
    extension Release.Server {
        @Memberwise
        public struct Machine: Sendable {
            public let source: Source
            public let builder: Builder
            public let registry: Registry
            public let engine: Engine
            public let web: Web
            public let host: Host
            public let publisher: Publisher
            public let queue: Queue
            @Default(Ledger.unknown) public let ledger: Ledger
            @Default(Vault.none) public let vault: Vault
            @Default(Vault.none) public let moves: Vault
            @Default(Mover.none) public let mover: Mover
            @Default({ (_: Keychain.Item) throws(Release.Server.Cause) -> Swift.String? in nil }) public let secret: @Sendable (Keychain.Item) throws(Release.Server.Cause) -> Swift.String?
            public let now: @Sendable () -> Time.Instant
            public let pause: @Sendable (Swift.Duration) async -> Void
            public let log: @Sendable (Swift.String) -> Void
            @Default({ () -> Swift.Duration in .zero }) public let elapsed: @Sendable () -> Swift.Duration
        }
    }

    extension Release.Server.Machine {
        func ticket() -> Cardinal? {
            let ticket = queue.take()
            if ticket == nil {
                log("no ticket could be taken in the release queue; this release does not wait for others")
            }
            return ticket
        }

        func current(_ ticket: Cardinal?) throws(Release.Server.Failure) {
            guard let ticket, queue.stopped(ticket) else { return }
            throw .replaced("a rollback or a founder release that was started after it")
        }
    }
#endif

#if Server
    extension Release.Server.Machine {
        public func freeze(_ schema: Release.Server.Database.Schema) throws(Release.Server.Failure) {
            do throws(Release.Server.Cause) {
                let address = try host.database(named: schema.addon)
                guard try mover.standing(of: schema.name, at: address) != nil else { throw schema.absent }
                try mover.freeze(schema.name, at: address)
                guard let standing = try mover.standing(of: schema.name, at: address), standing.refusing else {
                    throw .init("a table was added to \(schema) meanwhile; freeze it again")
                }
                log("\(schema) is frozen: its \(standing.tables) tables refuse every write, and reads go on")
            } catch { throw .unfrozen(error.text) }
        }

        public func thaw(_ schema: Release.Server.Database.Schema) throws(Release.Server.Failure) {
            do throws(Release.Server.Cause) {
                let address = try host.database(named: schema.addon)
                guard try mover.standing(of: schema.name, at: address) != nil else { throw schema.absent }
                try mover.thaw(schema.name, at: address)
                guard let standing = try mover.standing(of: schema.name, at: address), standing.writable else {
                    throw .init("\(schema) was frozen again meanwhile")
                }
                log("\(schema) is thawed: its \(standing.tables) tables take writes")
            } catch { throw .unthawed(error.text) }
        }

        @discardableResult
        public func compare(_ source: Release.Server.Database.Schema, with target: Release.Server.Database.Schema) throws(Release.Server.Failure) -> Release.Server.Contents.Comparison {
            let comparison: Release.Server.Contents.Comparison
            do throws(Release.Server.Cause) {
                comparison = .init(source: try contents(of: source), target: try contents(of: target))
            } catch { throw .uncompared(error.text) }
            for line in comparison.lines { log(line) }
            guard comparison.differences == .zero else {
                throw .different("\(comparison.differences) differ between \(source) and \(target); the table above names each")
            }
            log("\(source) and \(target) hold the same")
            return comparison
        }

        public func move(_ source: Release.Server.Database.Schema, to target: Release.Server.Database.Schema) throws(Release.Server.Failure) {
            let old: Release.Server.Database.Address
            let new: Release.Server.Database.Address
            do throws(Release.Server.Cause) {
                old = try host.database(named: source.addon)
                new = try host.database(named: target.addon)
                try refuse(unfrozen: source, at: old)
                try refuse(taken: target, at: new)
            } catch { throw .unmoved("\(error.text)\nnothing was written in the target") }

            do throws(Release.Server.Cause) { try carry(source, from: old, to: target, at: new) } catch {
                throw .unmoved("\(error.text)\n\(standing(target, at: new))")
            }
            log("moved \(source) into \(target)")
            do throws(Release.Server.Failure) { try compare(source, with: target) } catch {
                throw .different("\(error.reason)\n\(standing(target, at: new))")
            }
            do throws(Release.Server.Cause) { try refuse(unfrozen: source, at: old) } catch {
                throw .different("\(error.text), so it may hold rows that the target lacks\n\(standing(target, at: new))")
            }
        }

        public func copy(_ source: Release.Server.Database.Schema, to target: Release.Server.Database.Schema) throws(Release.Server.Failure) {
            let old: Release.Server.Database.Address
            let new: Release.Server.Database.Address
            do throws(Release.Server.Cause) {
                old = try host.database(named: source.addon)
                new = try host.database(named: target.addon)
                guard try mover.standing(of: source.name, at: old) != nil else { throw source.absent }
                try refuse(taken: target, at: new)
            } catch { throw .unmoved("\(error.text)\nnothing was written in the target") }
            do throws(Release.Server.Cause) { try carry(source, from: old, to: target, at: new) } catch {
                throw .unmoved("\(error.text)\n\(standing(target, at: new))")
            }
            log("copied \(source) into \(target); the source goes on taking writes")
        }

        public func rename(_ schema: Release.Server.Database.Schema, to target: Release.Server.Database.Schema) throws(Release.Server.Failure) {
            do throws(Release.Server.Cause) {
                guard schema.addon == target.addon else { throw .init("a new name moves no schema to another database") }
                let address = try host.database(named: schema.addon)
                try refuse(unfrozen: schema, at: address)
                try refuse(taken: target, at: address)
                tell(try mover.rename(schema.name, to: target.name, at: address), of: schema.name)
                log("\(schema) is now \(target), and still frozen")
            } catch { throw .unrenamed(error.text) }
        }

        private func contents(of schema: Release.Server.Database.Schema) throws(Release.Server.Cause) -> Release.Server.Contents {
            let address = try host.database(named: schema.addon)
            guard try mover.standing(of: schema.name, at: address) != nil else { throw schema.absent }
            return try mover.contents(of: schema.name, at: address)
        }

        private func refuse(unfrozen schema: Release.Server.Database.Schema, at address: Release.Server.Database.Address) throws(Release.Server.Cause) {
            guard let standing = try mover.standing(of: schema.name, at: address) else { throw schema.absent }
            guard standing.refusing else { throw .init("\(schema) is not frozen: \(standing.frozen) of its \(standing.tables) tables refuse writes") }
        }

        private func refuse(taken target: Release.Server.Database.Schema, at address: Release.Server.Database.Address) throws(Release.Server.Cause) {
            guard try mover.standing(of: target.name, at: address) == nil else {
                throw .init("there is already \(target); a move writes only a schema that it makes")
            }
        }

        private func tell(_ naming: [Swift.String], of name: ISO.`9075`.`2`.Identifier) {
            guard !naming.isEmpty else { return }
            log("the text of these functions may name the schema \(name.delimited), which a new name does not change: \(naming.joined(separator: ", "))")
        }

        private func carry(
            _ source: Release.Server.Database.Schema,
            from old: Release.Server.Database.Address,
            to target: Release.Server.Database.Schema,
            at new: Release.Server.Database.Address
        ) throws(Release.Server.Cause) {
            let backup = try moves.dump([source.name], at: old)
            log("dumped \(source) into \(backup.file)")
            let scratch = try moves.restore(backup, schemas: [source.name])
            defer {
                do throws(Release.Server.Cause) { try moves.drop(scratch) } catch {
                    log("the scratch database \(scratch.name.name) was not dropped, and holds a copy of the data:\n\(error.text)")
                }
            }
            log("restored the dump in a scratch database")
            tell(try mover.carry(source.name, of: scratch, beside: backup, to: new, as: target.name), of: source.name)
        }

        private func standing(_ target: Release.Server.Database.Schema, at address: Release.Server.Database.Address) -> Swift.String {
            do throws(Release.Server.Cause) {
                return try mover.standing(of: target.name, at: address) == nil
                    ? "the target holds nothing of this move"
                    : "the target holds \(target.name.delimited), whole but not proved the same; remove it by hand before the next move"
            } catch {
                return "whether the target holds \(target.name.delimited) is not known:\n\(error.text)"
            }
        }
    }
#endif
