#if App
    public import File_System
    public import File_System_Interface
    public import Process
    public import Process_Interface

    extension Release.App {
        public struct Machine: Sendable {
            let program: Process.Program

            public let reading: File.System.Reading

            public let writing: File.System.Writing

            public let project: Project

            public let locked: @Sendable () -> Swift.Bool

            public let home: Path::Path

            public let temporary: Path::Path

            public let now: @Sendable () -> Time.Instant

            public let log: @Sendable (Swift.String) -> Void

            public init(
                running: Process.Running,
                path: [Path::Path],
                reading: File.System.Reading,
                writing: File.System.Writing,
                project: Project,
                locked: @escaping @Sendable () -> Swift.Bool,
                home: Path::Path,
                temporary: Path::Path,
                now: @escaping @Sendable () -> Time.Instant,
                log: @escaping @Sendable (Swift.String) -> Void
            ) {
                self.program = .init(running: running, path: path)
                self.reading = reading
                self.writing = writing
                self.project = project
                self.locked = locked
                self.home = home
                self.temporary = temporary
                self.now = now
                self.log = log
            }
        }
    }

    extension Release.App.Machine {
        func run(_ arguments: [Swift.String], in directory: Path::Path? = nil) -> Process.Output {
            program.run(arguments, in: directory)
        }

        @discardableResult
        func execute(_ arguments: [Swift.String], in directory: Path::Path? = nil) throws(Release.App.Failure) -> Swift.String {
            let result = program.run(arguments, in: directory)
            guard result.succeeded else { throw .init("\(arguments.joined(separator: " ")) ended with \(result.exit)\n\(result.tail)") }
            return result.output
        }

        func succeeds(_ arguments: [Swift.String], in directory: Path::Path? = nil) -> Swift.Bool {
            program.run(arguments, in: directory).succeeded
        }

        func exists(_ path: Path::Path) -> Swift.Bool { reading.exists(at: path) }

        func bytes(_ path: Path::Path) -> [Byte]? {
            do { return try reading.bytes(at: path) } catch { return nil }
        }

        func text(_ path: Path::Path) -> Swift.String? {
            bytes(path).map { Swift.String(decoding: $0, as: UTF8.self) }
        }

        func read(_ path: Path::Path) throws(Release.App.Failure) -> Swift.String {
            guard let text = text(path) else { throw .init("could not read \(path)") }
            return text
        }

        func write(_ text: Swift.String, to path: Path::Path) throws(Release.App.Failure) {
            do {
                try writing.write([Byte](utf8: text), to: path, intermediates: .created, options: .init())
            } catch {
                throw .init("could not write \(path): \(error)")
            }
        }

        func remove(_ path: Path::Path) {
            guard exists(path) else { return }
            do { try writing.delete(at: path, contents: .deleted) } catch {}
        }

        func copy(_ source: Path::Path, to destination: Path::Path) throws(Release.App.Failure) {
            remove(destination)
            try execute(["ditto", source.string, destination.string])
        }

        func create(_ directory: Path::Path) throws(Release.App.Failure) {
            try execute(["mkdir", "-p", directory.string])
        }

        func list(_ directory: Path::Path) -> [File.Directory.Entry] {
            do { return try reading.list(at: File.Directory(directory)) } catch { return [] }
        }

        func walk(_ directory: Path::Path) -> [(name: Swift.String, path: Path::Path, kind: File.Directory.Entry.Kind)] {
            var found: [(name: Swift.String, path: Path::Path, kind: File.Directory.Entry.Kind)] = []
            var pending = [directory]
            while let next = pending.popLast() {
                for (entry, path) in list(next).compactMap({ entry in entry.validPath.map { (entry, $0) } }) {
                    found.append(("\(entry.name)", path, entry.type))
                    if entry.type == .directory { pending.append(path) }
                }
            }
            return found
        }

        func clean(_ directory: Path::Path) -> Swift.Bool {
            let status = program.run(["git", "status", "--porcelain"], in: directory)
            return status.succeeded && status.output.isEmpty
        }

        func commit(_ message: Swift.String, in directory: Path::Path) throws(Release.App.Failure) {
            guard !succeeds(["git", "diff", "--cached", "--quiet"], in: directory) else { return }
            try execute(["git", "commit", "-qm", message], in: directory)
        }

        func pin(_ repository: Path::Path) throws(Release.App.Failure) {
            log("pinning every dependency to its latest")
            try execute(["swift", "package", "update"], in: repository)
        }

        func commitRelease(_ message: Swift.String, in repository: Path::Path) throws(Release.App.Failure) {
            if exists(repository / ("Package.resolved" as Path::Path)) {
                try execute(["git", "add", "--force", "Package.resolved"], in: repository)
            }
            try execute(["git", "commit", "-qam", message], in: repository)
        }

        func cleanBesidesPins(_ repository: Path::Path) -> Swift.Bool {
            let status = program.run(["git", "status", "--porcelain", "--", ".", ":(exclude)Package.resolved"], in: repository)
            return status.succeeded && status.output.isEmpty
        }

        func today() -> ISO.`8601`.`1`.CalendarDate? {
            do { return try ISO.`8601`.`1`.CalendarDate(now(), in: .utc) } catch { return nil }
        }

        func scratch(_ name: Swift.String) throws(Release.App.Failure) -> Path::Path {
            let folder = try Release.App.path("\(temporary.string)/app-release-\(name)-\(now().seconds)-\(now().nanoseconds)")
            try create(folder)
            return folder
        }
    }
#endif
