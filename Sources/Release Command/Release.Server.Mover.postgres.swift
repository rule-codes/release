#if Command
    import File_System
    import File_System_Interface
    import ISO_9075_2
    import Kernel_File
    import Path
    package import Process
    import Process_Interface
    package import Release_Server

    extension Release.Server.Mover {
        package static func postgres(local: Release.Server.Local, program: Process.Program) -> Self {
            let tools = Release.Server.Tools(program: program)
            return Self(
                standing: { input throws(Release.Server.Cause) in
                    try Self.standing(in: tools.ask(Self.counting(input.schema), at: input.address))
                },
                freeze: { input throws(Release.Server.Cause) in _ = try tools.ask(Self.freezing(input.schema), at: input.address) },
                thaw: { input throws(Release.Server.Cause) in
                    _ = try tools.ask(Self.opening(input.schema), at: input.address)
                    do throws(Release.Server.Cause) { _ = try tools.ask(Self.clearing(input.schema), at: input.address) } catch {
                        throw .init("\(error.text)\nits tables take writes again, but the triggers of the freeze, switched off, were not all removed; thaw it again")
                    }
                },
                carry: { input throws(Release.Server.Cause) in
                    let copy = input.scratch.name.name
                    for statement in [Self.opening(input.schema), Self.clearing(input.schema)] { _ = try tools.ask(statement, at: local.address, in: copy) }
                    var naming: [Swift.String] = []
                    if input.name != input.schema {
                        _ = try tools.ask("DROP SCHEMA IF EXISTS \(input.name.delimited)", at: local.address, in: copy)
                        _ = try tools.ask("ALTER SCHEMA \(input.schema.delimited) RENAME TO \(input.name.delimited)", at: local.address, in: copy)
                        naming = try tools.ask(Self.naming(input.schema, in: input.name), at: local.address, in: copy).split(separator: "\n").map(Swift.String.init)
                    }
                    try Self.carry(input.name, from: local.address, in: copy, to: input.address, beside: input.backup.file, tools: tools)
                    return naming
                },
                rename: { input throws(Release.Server.Cause) in
                    _ = try tools.ask("ALTER SCHEMA \(input.schema.delimited) RENAME TO \(input.name.delimited)", at: input.address)
                    return try tools.ask(Self.naming(input.schema, in: input.name), at: input.address).split(separator: "\n").map(Swift.String.init)
                },
                contents: { input throws(Release.Server.Cause) in
                    try Self.contents(in: tools.ask(Self.listing(input.schema), at: input.address))
                }
            )
        }

        private static func carry(
            _ schema: ISO.`9075`.`2`.Identifier,
            from local: Release.Server.Database.Address,
            in copy: Swift.String,
            to target: Release.Server.Database.Address,
            beside backup: Path::Path,
            tools: Release.Server.Tools
        ) throws(Release.Server.Cause) {
            guard let shape = Path::Path(checking: "\(backup).moved"), let piece = Path::Path(checking: "\(backup).piece") else {
                throw .init("\(backup) takes no name beside it")
            }
            defer { for file in [shape, piece] { do { try File.System.Writing.system.delete(at: file, contents: .kept) } catch {} } }
            let arriving = Self.arriving(schema)
            _ = try tools.ask("ALTER SCHEMA \(schema.delimited) RENAME TO \(arriving.delimited)", at: local, in: copy)
            try tools.run(Release.Server.Vault.dumping([arriving], to: shape, of: copy) + ["--schema-only"], at: local)
            _ = try tools.ask(Self.preparing(), at: local, in: copy)
            _ = try tools.ask(Self.cutting(arriving), at: local, in: copy)
            let restoring = ["pg_restore", "--single-transaction", "--exit-on-error", "--no-owner", "--no-privileges", "--dbname", ""]
            do throws(Release.Server.Cause) {
                try Self.again { () throws(Release.Server.Cause) in
                    _ = try tools.ask(Self.leaving(arriving), at: target)
                    _ = try tools.ask(Self.preparing(), at: target)
                    try tools.run(restoring + ["--section", "pre-data", shape.string], at: target)
                }
                let numbers = try tools.ask("SELECT n FROM \(Self.halfway.delimited).pieces ORDER BY n", at: local, in: copy).split(separator: "\n").map(Swift.String.init)
                let place = Self.literal(piece.string)
                for number in numbers {
                    _ = try tools.asking(
                        ["\\copy (SELECT landing, body FROM \(Self.halfway.delimited).pieces WHERE n = \(number)) TO \(place) (FORMAT binary)"],
                        at: local,
                        in: copy
                    )
                    try Self.again { () throws(Release.Server.Cause) in
                        _ = try tools.asking(
                            ["CREATE TEMP TABLE piece (landing text, body bytea)", "\\copy pg_temp.piece FROM \(place) (FORMAT binary)", Self.landing(number)],
                            at: target
                        )
                    }
                }
                let counters = try tools.ask(Self.counters(arriving), at: local, in: copy)
                if counters.contains("setval") { try Self.again { () throws(Release.Server.Cause) in _ = try tools.ask(counters, at: target) } }
                try Self.again { () throws(Release.Server.Cause) in try tools.run(restoring + ["--section", "post-data", shape.string], at: target) }
                try Self.again { () throws(Release.Server.Cause) in _ = try tools.ask(Self.leaving(nil), at: target) }
                _ = try tools.ask("ALTER SCHEMA \(arriving.delimited) RENAME TO \(schema.delimited)", at: target)
            } catch {
                do throws(Release.Server.Cause) { try Self.again { () throws(Release.Server.Cause) in _ = try tools.ask(Self.leaving(arriving), at: target) } } catch let left {
                    throw .init("\(error.text)\nthe schemas \(Self.halfway.delimited) and \(arriving.delimited), half made, were not removed from the target:\n\(left.text)")
                }
                throw error
            }
        }

        static let folder: Path::Path = "moves"

        static let uploads = 30

        static func again(_ upload: () throws(Release.Server.Cause) -> Void) throws(Release.Server.Cause) {
            for _ in 1..<Self.uploads {
                do throws(Release.Server.Cause) { return try upload() } catch {
                    guard Self.broke(error.text) else { throw error }
                }
            }
            try upload()
        }

        static func broke(_ text: Swift.String) -> Bool {
            ["bad record mac", "SSL SYSCALL error", "server closed the connection unexpectedly", "could not receive data from server", "could not send data to server", "timeout expired"]
                .contains { text.contains($0) }
        }

        static func standing(in text: Swift.String) throws(Release.Server.Cause) -> Release.Server.Standing? {
            guard let line = text.split(separator: "\n").first else { return nil }
            let fields = line.split(separator: "|")
            guard fields.count == 3, let tables = Swift.UInt(fields[0]), let frozen = Swift.UInt(fields[1]) else { throw .init("psql did not say whether the schema is frozen") }
            return .init(tables: .init(tables), frozen: .init(frozen), marked: fields[2] == "t")
        }

        static func contents(in text: Swift.String) throws(Release.Server.Cause) -> Release.Server.Contents {
            var entries: [Release.Server.Contents.Entry] = []
            for record in (text.last == "\n" ? text.dropLast() : text[...]).split(separator: "\u{1E}") {
                let fields = record.split(separator: "\u{1F}", omittingEmptySubsequences: false)
                guard fields.count == 3, let kind = Release.Server.Contents.Kind(rawValue: Swift.String(fields[0])) else { throw .init("psql did not list what the schema holds") }
                entries.append(.init(kind: kind, name: Swift.String(fields[1]), value: Swift.String(fields[2])))
            }
            return .init(entries)
        }
    }
#endif
