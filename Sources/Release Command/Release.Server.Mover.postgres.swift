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
                    guard let file = Path::Path(checking: "\(input.backup.file).moved") else { throw .init("\(input.backup.file) takes no name beside it") }
                    defer { do { try File.System.Writing.system.delete(at: file, contents: .kept) } catch {} }
                    try tools.run(Release.Server.Vault.dumping([input.name], to: file, of: copy), at: local.address)
                    try tools.run(
                        ["pg_restore", "--single-transaction", "--exit-on-error", "--no-owner", "--no-privileges", "--dbname", "", file.string],
                        at: input.address
                    )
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

        static let folder: Path::Path = "moves"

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
