#if Command
    import File_System
    import File_System_Interface
    import ISO_9075_2
    import Kernel_File
    package import Path
    import Process
    package import Process_Interface
    package import Release_Server
    package import Time

    extension Release.Server.Vault {
        package static func files(
            in folder: Path::Path,
            product: Swift.String,
            local: Release.Server.Local,
            program: Process.Program,
            now: @escaping @Sendable () -> Time.Instant
        ) -> Self {
            let shelf = Shelf(folder: folder, product: product)
            let tools = Release.Server.Tools(program: program)
            return Self(
                dump: { input throws(Release.Server.Cause) in
                    try tools.run(["mkdir", "-p", folder.string])
                    try tools.run(["chmod", "700", folder.string])
                    let made = now().floored(to: Time.Second.self)
                    let backup = Release.Server.Backup(file: try shelf.file(made), made: made)
                    let part = try shelf.beside(backup, "part")
                    try shelf.enter(made)
                    do throws(Release.Server.Cause) {
                        do throws(Release.Server.Cause) {
                            try tools.run(Self.dumping(input.schemas, to: part), at: input.address)
                        } catch {
                            guard "\(error)".contains("no matching schemas were found"),
                                try tools.ask(Self.tables, at: input.address).trimming(where: \.isWhitespace) == "0"
                            else { throw error }
                            try tools.run(Self.dumping([], to: part), at: input.address)
                        }
                        try tools.run(["mv", "-n", part.string, backup.file.string])
                        guard File.System.Reading.system.exists(at: backup.file), !File.System.Reading.system.exists(at: part) else {
                            throw .init("the finished dump did not get its name \(backup.file)")
                        }
                    } catch {
                        shelf.remove(part)
                        throw error
                    }
                    shelf.prune(keeping: Release.Server.Backup.kept, at: made)
                    return backup
                },
                newest: { _ throws(Release.Server.Cause) in try shelf.newest() },
                restore: { input throws(Release.Server.Cause) in
                    let names = Self.names(product)
                    for left in try tools.ask(names.listing, at: local.address, in: "postgres").split(separator: "\n") {
                        try tools.run(Self.dropping(Swift.String(left)), at: local.address)
                    }
                    let name = ISO.`9075`.`2`.Identifier("\(names.prefix)\(now().seconds)")
                    try tools.run(["createdb", "--template", "template0", "--encoding", "UTF8", name.name], at: local.address)
                    do throws(Release.Server.Cause) {
                        let drops = input.schemas.map { "DROP SCHEMA IF EXISTS \($0.delimited)" }.joined(separator: "; ")
                        _ = try tools.ask(drops, at: local.address, in: name.name)
                        try tools.run(
                            ["pg_restore", "--exit-on-error", "--no-owner", "--no-privileges", "--dbname", name.name, input.backup.file.string],
                            at: local.address
                        )
                        return try local.scratch(name)
                    } catch {
                        do throws(Release.Server.Cause) { try tools.run(Self.dropping(name.name), at: local.address) } catch let left {
                            throw .init("\(error.text)\nthe scratch database \(name.name) was not dropped, and may hold a copy of the data:\n\(left.text)")
                        }
                        throw error
                    }
                },
                migrations: { input throws(Release.Server.Cause) in
                    try tools.ask(Release.Server.Migration.statement, at: local.address, in: input.scratch.name.name)
                        .split(separator: "\n").map { Release.Server.Migration($0) }
                },
                objects: { input throws(Release.Server.Cause) in
                    try tools.ask(Release.Server.Migration.shape, at: local.address, in: input.scratch.name.name)
                        .split(separator: "\n").map(Swift.String.init)
                },
                drop: { input throws(Release.Server.Cause) in try tools.run(Self.dropping(input.scratch.name.name), at: local.address) },
                record: { input throws(Release.Server.Cause) in
                    let proof = input.proof
                    let lines = [proof.backup.file.lastComponent.map { "dump \($0)" }, "commit \(proof.commit)", "proved \(proof.made.seconds)"].compactMap { $0 }
                    try shelf.write((lines + proof.migrations.map { "migration \($0.name)" }).joined(separator: "\n") + "\n", try shelf.beside(proof.backup, "proof"))
                },
                hold: { input throws(Release.Server.Cause) in try shelf.hold(input.backup, migrations: input.migrations) },
                retained: { _ throws(Release.Server.Cause) in try shelf.retained(keeping: Release.Server.Backup.kept, at: now()) }
            )
        }

        static let tables = """
            SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace \
            WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S') AND NOT starts_with(n.nspname, 'pg_') AND n.nspname <> 'information_schema' \
            AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e')
            """

        static func dumping(_ schemas: [ISO.`9075`.`2`.Identifier], to file: Path::Path, of database: Swift.String? = nil) -> [Swift.String] {
            ["sh", "-c", #"umask 077; exec "$@""#, "sh", "pg_dump", "--format", "custom", "--no-owner", "--no-privileges"]
                + (schemas.isEmpty ? ["--exclude-schema", "*", "--exclude-extension", "*"] : schemas.flatMap { ["--schema", $0.delimited] })
                + ["--exclude-table", "*.spatial_ref_sys", "--file", file.string]
                + (database.map { ["--dbname", $0] } ?? [])
        }

        static func dropping(_ name: Swift.String) -> [Swift.String] { ["dropdb", "--force", "--if-exists", name] }

        static func names(_ product: Swift.String) -> (prefix: Swift.String, listing: Swift.String) {
            let word = product.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "_" }
            let prefix = "release_restore_" + Swift.String(word) + "_"
            return (prefix, "SELECT datname FROM pg_database WHERE starts_with(datname, '\(prefix)')")
        }
    }
#endif
