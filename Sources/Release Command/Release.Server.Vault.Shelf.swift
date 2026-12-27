#if Command
    import File_System
    import File_System_Interface
    import Kernel_File
    import Path
    import Release_Server
    import Time

    extension Release.Server.Vault {
        struct Shelf: Sendable {
            let folder: Path::Path

            let product: Swift.String
        }
    }

    extension Release.Server.Vault.Shelf {
        static let day: Swift.Duration = .seconds(86_400)

        private var list: Path::Path { folder / ("made" as Path::Path) }

        func file(_ made: Time.Instant) throws(Release.Server.Cause) -> Path::Path { try named("\(product)-\(made.seconds).dump") }

        func beside(_ backup: Release.Server.Backup, _ ending: Swift.String) throws(Release.Server.Cause) -> Path::Path {
            try named("\(product)-\(backup.made.seconds).dump.\(ending)")
        }

        private func named(_ name: Swift.String) throws(Release.Server.Cause) -> Path::Path {
            guard let path = folder.appended(name) else { throw .init("\(name) is no name of a file in \(folder)") }
            return path
        }

        func write(_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) {
            do throws(File.System.Write.Atomic.Error) {
                try File.System.Writing.system.write(
                    text.utf8.map(Byte.init(bitPattern:)),
                    to: path,
                    intermediates: .required,
                    options: .init(preservation: [], permissions: [.owner.read, .owner.write])
                )
            } catch {
                throw .init("\(path) was not written: \(error)")
            }
        }

        private func entered() -> [Time.Instant] {
            (Release.Server.Command.read(list) ?? "").split(separator: "\n").compactMap { Int64($0) }.sorted().map { Time.Instant(secondsSinceUnixEpoch: $0) }
        }

        private func enter(_ all: [Time.Instant]) throws(Release.Server.Cause) {
            try write(all.map { "\($0.seconds)\n" }.joined(), list)
        }

        func enter(_ made: Time.Instant) throws(Release.Server.Cause) {
            let before = entered()
            guard !before.contains(made), !exists(try file(made)) else { throw .init("a backup of this second is made already: \(try file(made))") }
            try enter(before + [made])
        }

        private func exists(_ path: Path::Path) -> Swift.Bool { File.System.Reading.system.exists(at: path) }

        private func backups() throws(Release.Server.Cause) -> [Release.Server.Backup] {
            var found: [Release.Server.Backup] = []
            for made in entered() {
                let file = try file(made)
                if exists(file) { found.append(.init(file: file, made: made)) }
            }
            return found
        }

        func newest() throws(Release.Server.Cause) -> Release.Server.Backup? { try backups().last }

        func remove(_ path: Path::Path) {
            do { try File.System.Writing.system.delete(at: path, contents: .kept) } catch {}
        }

        func prune(keeping count: Cardinal, at now: Time.Instant) {
            do throws(Release.Server.Cause) {
                let kept = Swift.Set(try backups().reversed().enumerated().filter { Cardinal(Swift.UInt($0.offset)) < count }.map(\.element.made))
                var left: [Time.Instant] = []
                for made in entered() {
                    let backup = Release.Server.Backup(file: try file(made), made: made)
                    let part = try beside(backup, "part")
                    let dumping = exists(part) && now - made < Self.day
                    if kept.contains(made) || dumping {
                        left.append(made)
                        continue
                    }
                    for path in [backup.file, part, try beside(backup, "proof")] { remove(path) }
                    if exists(backup.file) || exists(part) { left.append(made) }
                }
                try enter(left)
            } catch {
                print("the older backups in \(folder) were not removed: \(error.text)")
            }
        }
    }
#endif
