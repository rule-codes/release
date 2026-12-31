#if Command
    public import Command
    public import Release_Server
    import Environment
    import File_System
    import File_System_Interface
    import Git
    import ISO_9945_Kernel_Time
    import Kernel
    import Kernel_File
    import Path
    import Process
    import Process_Current
    import Process_Interface
    import Time

    extension Release.Server {
        public struct Command: Hashable {
            public init() {}
        }
    }

    extension Release.Server.Command {
        public static func main(
            arguments: [Swift.String]? = nil,
            _ server: @autoclosure () throws(Release.Server.Cause) -> Release.Server,
            source file: Swift.String = #filePath,
            services: (Workspace) -> Services
        ) async -> Never {
            let given = arguments ?? Array(CommandLine.arguments.dropFirst())
            guard let order = Self.order(given) else { Process.Exit.normal(refused(given)) }
            let release: Release.Server
            do throws(Release.Server.Cause) { release = try server() } catch {
                print("error: the server's release names a value that is not valid: \(error.text)")
                Process.Exit.normal(1)
            }
            guard let home = Environment.read("HOME").flatMap({ Path::Path(checking: $0) }) else {
                print("error: HOME is not set, and the release clone is under it")
                Process.Exit.normal(1)
            }
            let program = Process.Program(running: .spawn, path: path(existing: Environment.read("PATH"), home: home))
            let log = Self.log(for: release, home: home, continuing: Environment.read(Log.continued))
            if order.renews, !Environment.read.isSet(updated), let package = Path::Path(checking: file).flatMap(Self.package(of:)) {
                let code = update(package: package, swift: swift(release.toolchain.version, home: home), home: home, program: program, log: log)
                if let code { Process.Exit.normal(code) }
            }
            let machine: Release.Server.Machine
            do throws(Release.Server.Cause) { machine = try Self.machine(for: release, home: home, program: program, source: file, log: log, services: services) } catch {
                Self.end(1, "error: " + error.text, log)
            }
            let (code, words) = await Self.carried(out: order, by: release, on: machine)
            Self.end(code, words, log)
        }

        static func refused(_ arguments: [Swift.String]) -> Int32 {
            do throws(Command::Command.Error) {
                _ = try parse(arguments)
            } catch {
                if case .helpRequested = error {
                    print(help, terminator: "")
                } else {
                    print(Command::Command.Diagnostic.message(for: error))
                }
                return Command::Command.Diagnostic.exit(for: error).code
            }
            print("error: \(arguments.joined(separator: " ")) names no order of a release")
            return 64
        }

        static func carried(out order: Order, by server: Release.Server, on machine: Release.Server.Machine) async -> (code: Int32, words: Swift.String?) {
            do throws(Release.Server.Failure) {
                switch order {
                case .release(let mode, let migrations):
                    let held = try await server.run(machine, mode, migrating: migrations).held
                    return (0, held.isEmpty ? nil : "released WITHOUT the newest \(Release.Server.names(held)), as ordered")

                case .rollback: _ = try await server.rollback(machine)
                case .backup: _ = try server.backup(machine)
                case .restore(let commit): _ = try await server.restore(machine, commit)

                case .update:
                    if try await server.update(machine) == .unrecorded { return (1, "error: the tested pins were not recorded on main") }

                case .freeze(let schema): try machine.freeze(schema)
                case .thaw(let schema): try machine.thaw(schema)
                case .move(let source, let target): try machine.move(source, to: target)
                case .copy(let source, let target): try machine.copy(source, to: target)
                case .rename(let source, let target): try machine.rename(source, to: target)
                case .compare(let source, let target): try machine.compare(source, with: target)
                }
                return (0, nil)
            } catch {
                switch error {
                case .replaced, .stopped: return (0, "not released: " + error.reason)
                default: return (1, "error: " + error.reason + "\nfailed: " + error.step)
                }
            }
        }

        static func end(_ code: Int32, _ words: Swift.String?, _ log: Log) -> Never {
            Process.Exit.normal(closed(code, words, log))
        }

        static func closed(_ code: Int32, _ words: Swift.String?, _ log: Log) -> Int32 {
            if let words { log(words) }
            print(log.named)
            return code
        }

        static func log(for server: Release.Server, home: Path::Path, continuing before: Swift.String?) -> Log {
            if let continued = before.flatMap({ Path::Path(checking: $0) }) {
                return .opened(continued, continuing: true)
            }
            let folder = home / ("Library/Logs/release" as Path::Path)
            let file = clone(of: server.repository).flatMap {
                Log.file(in: folder, clone: $0, seconds: Time.Instant.realtime().seconds, process: "\(Kernel.Process.current)")
            }
            return .opened(file, continuing: false)
        }

        package static func order(_ arguments: [Swift.String]) -> Order? {
            let words = arguments.prefix { $0 != migrating }
            let names = arguments.dropFirst(words.count + 1)
            guard names.isEmpty == (words.count == arguments.count), !names.contains(where: { $0.isEmpty || $0 == migrating }) else { return nil }
            let migrations = names.map { Release.Server.Migration($0) }
            func release(_ mode: Release.Server.Mode) -> Order { .release(mode, migrating: migrations) }
            let rest = words.dropFirst()
            switch words.first {
            case nil: return release(.normal)

            case "founder" where !rest.contains(where: { $0.hasPrefix("-") }):
                return release(.founder(newest: rest.map { .init($0) }))

            case "without" where !rest.isEmpty && !rest.contains(where: { $0.hasPrefix("-") }):
                return release(.without(rest.map { .init($0) }))

            case "at" where rest.count == 1: return rest.first.flatMap(object).map { release(.at($0)) }
            case "back" where rest.count == 1: return rest.first.flatMap(object).map { release(.back($0)) }
            case "dry-run" where rest.isEmpty: return release(.dry)
            case "restore" where rest.count == 1 && names.isEmpty: return rest.first.flatMap(object).map { .restore($0) }
            case "restore" where rest.isEmpty && names.isEmpty: return .restore(nil)
            case "backup" where rest.isEmpty && names.isEmpty: return .backup
            case "rollback" where rest.isEmpty && names.isEmpty: return .rollback
            case "update" where rest.isEmpty && names.isEmpty: return .update
            case "freeze" where names.isEmpty: return schema(rest).map { .freeze($0) }
            case "thaw" where names.isEmpty: return schema(rest).map { .thaw($0) }
            case "move" where names.isEmpty: return schemas(rest, between: "to").map { .move($0.source, to: $0.target) }
            case "copy" where names.isEmpty: return schemas(rest, between: "to").map { .copy($0.source, to: $0.target) }
            case "rename" where names.isEmpty: return schemas(rest, between: "to").flatMap { $0.source.addon == $0.target.addon ? .rename($0.source, to: $0.target) : nil }
            case "compare" where names.isEmpty: return schemas(rest, between: "with").map { .compare($0.source, with: $0.target) }
            default: return nil
            }
        }

        static func schema(_ words: ArraySlice<Swift.String>) -> Release.Server.Database.Schema? {
            guard words.count == 2, let addon = words.first, let name = words.last, !addon.isEmpty, !addon.hasPrefix("-"), !name.isEmpty else { return nil }
            return .init(addon: .init(_unchecked: addon), name: .init(name))
        }

        static func schemas(
            _ words: ArraySlice<Swift.String>,
            between word: Swift.String
        ) -> (source: Release.Server.Database.Schema, target: Release.Server.Database.Schema)? {
            guard words.count == 5, words.dropFirst(2).first == word, let source = schema(words.prefix(2)), let target = schema(words.suffix(2)) else { return nil }
            return (source, target)
        }

        static let migrating = "migrating"

        static func object(_ text: Swift.String) -> Git.Object.ID? {
            do { return try Git.Object.ID(text) } catch { return nil }
        }

        static let cache: Path::Path = "Library/Caches/rule-codes-release"

        static let publications: Path::Path = "Library/Caches/rule-codes-release-publications"

        public static func parse(_ arguments: [Swift.String]) throws(Command::Command.Error) -> Self {
            try Command::Command.parse(Self.self, from: arguments, initial: Self())
        }

        public static var help: Swift.String {
            var text = ""
            Command::Command.Help<Self>().serialize(schema, into: &text)
            return text
        }

        package static func machine(
            for server: Release.Server,
            home: Path::Path,
            program: Process.Program,
            source file: Swift.String? = nil,
            log: Log = Log(file: nil),
            services: (Workspace) -> Services
        ) throws(Release.Server.Cause) -> Release.Server.Machine {
            let clock = _Concurrency.ContinuousClock()
            let began = clock.now
            guard let name = clone(of: server.repository), let deploy = Path::Path(checking: "\(name).deploy"), let releases = Path::Path(checking: "\(name).releases"),
                let ledger = Path::Path(checking: "\(name).images")
            else { throw .init("\(server.repository) names no repository to clone") }
            let caches = home / ("Library/Caches" as Path::Path)
            let clone = caches / name
            let package = server.folder.map { clone / $0 } ?? clone
            let chosen = services(
                Workspace(
                    server: server,
                    package: package,
                    deploy: caches / deploy,
                    program: program,
                    write: { text, path throws(Release.Server.Cause) in try write(text, path) },
                    read: { read($0) }
                )
            )
            let now: @Sendable () -> Time.Instant = { Time.Instant.realtime() }
            let local = try Release.Server.Local.named(Environment.read(Release.Server.Local.variable), user: Environment.read("USER"))
            let vault: Release.Server.Vault
            let moves: Release.Server.Vault
            if let database = server.database {
                let folder = home / database.backup
                vault = .files(in: folder, product: server.product.underlying, local: local, program: program, now: now)
                moves = .files(in: folder / Release.Server.Mover.folder, product: "move_\(server.product.underlying)", local: local, program: program, now: now)
            } else {
                vault = .none
                moves = .none
            }
            return Release.Server.Machine(
                source: .git(server, clone: clone, migrating: file.flatMap { Path::Path(checking: $0) }.flatMap(Self.migrating(beside:))),
                builder: .swift(
                    server,
                    package: package,
                    home: home,
                    swift: swift(server.toolchain.version, home: home),
                    cache: home / Self.cache,
                    program: program,
                    log: { log($0) }
                ),
                registry: chosen.registry,
                engine: chosen.engine,
                web: .network,
                host: chosen.host,
                publisher: .git(in: home / Self.publications, token: Release.Server.Publisher.keychain),
                queue: .files(caches / releases, program: program),
                ledger: .file(caches / ledger),
                vault: vault,
                moves: moves,
                mover: .postgres(local: local, program: program),
                secret: Release.Server.Publisher.keychain,
                now: now,
                pause: { await wait($0) },
                log: { log($0) },
                elapsed: { began.duration(to: clock.now) }
            )
        }

        static func migrating(beside file: Path::Path) -> Git.Path? {
            guard var folder = package(of: file) else { return nil }
            var names = [Release.Server.Migration.File.name]
            while !File.System.Reading.system.exists(at: folder / (".git" as Path::Path)) {
                guard let name = folder.lastComponent, let parent = folder.parent else { return nil }
                names.append("\(name)")
                folder = parent
            }
            return "\(names.reversed().joined(separator: "/"))"
        }

        static let day: Swift.Duration = .seconds(86_400)

        static func wait(_ duration: Swift.Duration) async {
            var left = duration
            while left > .zero {
                let part = min(left, day)
                do { try await _Concurrency.ContinuousClock().sleep(for: part) } catch { return }
                left -= part
            }
        }

        static func write(_ text: Swift.String, _ path: Path::Path, _ writing: File.System.Writing = .system) throws(Release.Server.Cause) {
            do {
                try writing.write(
                    text.utf8.map(Byte.init(bitPattern:)),
                    to: path,
                    intermediates: .created,
                    options: .init()
                )
            } catch {
                throw .init("\(path) was not written: \(error)")
            }
        }

        static func read(_ path: Path::Path) -> Swift.String? {
            do {
                let bytes = try File.System.Reading.system.bytes(at: path)
                return Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
            } catch {
                return nil
            }
        }

        public static func path(existing: Swift.String?, home: Path::Path) -> [Path::Path] {
            var entries = (existing ?? "").split(separator: ":").compactMap { Path::Path(checking: Swift.String($0)) }
            let standard: [Path::Path] = ["/opt/homebrew/bin", "/opt/homebrew/opt/postgresql@18/bin", "/usr/local/bin", home / (".local/bin" as Path::Path), "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            for directory in standard where !entries.contains(directory) {
                entries.append(directory)
            }
            return entries
        }

        public static func clone(of repository: IETF.RFC.`3986`.URI) -> Path::Path? {
            let segments = repository.path.filter { !$0.isEmpty }
            guard let last = segments.last else { return nil }
            let name = last.hasSuffix(".git") ? Swift.String(last.dropLast(4)) : last
            return Path::Path(checking: name)
        }

        public static func swift(_ version: Version.Semantic, home: Path::Path) -> Path::Path {
            let installed = home / ("Library/Developer/Toolchains" as Path::Path)
            guard let swift = installed.appended("swift-\(version)-RELEASE.xctoolchain").map({ $0 / ("usr/bin/swift" as Path::Path) }), File.System.Reading.system.exists(at: swift) else {
                return "/usr/bin/swift"
            }
            return swift
        }
    }

    extension Release.Server.Command: Command::Command.`Protocol` {
        public static var configuration: Command::Command.Configuration {
            Command::Command.Configuration(
                name: "release",
                abstract: "Release this server: the latest main, built, checked, deployed and healthy.",
                discussion: """
                    Without an argument it makes the release clone exactly main, takes the newest of the product's own \
                    packages, and no other, over the pins main holds, builds the static Linux binary and its image, runs the image beside a throwaway database \
                    that the image before it migrated, asks it the server's own requests, makes a backup of the live database and \
                    proves its restore, pushes the image and hands it to the Clever Cloud application. An image made before from the same commit is not built again. The commit it builds from is the one \
                    the server states, and it is recorded on main: when main moved meanwhile, it is merged into main. When \
                    the live server does not answer as expected, the image before runs again. When the build fails, it stops, and \
                    names the product's own packages that broke it. It runs only the tests the server requires: the \
                    others are run by CI and the session that pushes. Before all this it builds itself again when main of rule-codes/release moved, \
                    and goes on as it was when that does not build.

                    A server may require tests, each by a name `swift test --filter` takes. A release runs them on the Mac, \
                    at the commit and pins it releases, beside the throwaway database when the server names a check, before \
                    it pushes the image. A required test that fails, is skipped or matches no test stops the release, which \
                    names it. Founder mode and `dry-run` run them too.

                    A release moves only the server's own packages. It takes the newest of them over the pins main holds, and \
                    every other package stays where it is; a server that names none is built on those pins as they are. Only a \
                    first release, with no pins on main, takes every package at its latest.

                    The server's repository holds an executable that is one call, in a package of its own that keeps no \
                    `Package.resolved` in git. A release is

                    lockf -k /tmp/swift-release.lock sh -c 'p=<server>-release; swift build --package-path $p || swift package update --package-path $p; swift run --package-path $p'

                    The command updates itself in two places. When its build is sound, it updates its own package as \
                    described above. When the build is not sound, because a dependency of the command was broken at the pins \
                    of the local pin file, the executable cannot run to update anything: the `swift build` fails, \
                    `swift package update` then resolves the command's own dependencies afresh, and `swift run` builds on the \
                    newest heads. Once the broken package is repaired, the same command runs again with no step by hand.

                    A server with a database is released only over a proved backup. The release dumps the server's schemas with \
                    pg_dump into the folder its release package names, restores that dump with pg_restore into an empty scratch \
                    database on a PostgreSQL of this machine, and runs the new image's migrations there. It refuses when a step of \
                    this fails, when the backup is older than 90 minutes at the deploy, when a migration that ran is not \
                    named, or when the order names one that did not run. An order names them at its end, each as one argument: \
                    `migrating '<schema>.<table>: <name>' ...`. They may also stand in the file `Migrating.txt` in the folder \
                    of the server's release package, one name a line, as committed at the commit that is released; the job that \
                    adds a migration writes it, and a name that stays there after it ran is no refusal. The release says of each \
                    migration where its name came from. A release that runs none needs none named. When it records none and yet \
                    changes a table, each change counts as one, named `unrecorded, ...`. A refusal prints the words to \
                    give. The PostgreSQL is postgres://$USER@127.0.0.1:5432, or the address in RELEASE_POSTGRES_URI. The live \
                    database's address is asked of the host when it is used, and is in no line and no file.

                    `backup` makes that dump alone. Of the dumps this command made it keeps the newest seven, and for at least 30 days \
                    each one made before a release that ran a migration; it says which it keeps and why, and removes the others. \
                    It removes no other file.

                    `restore [commit]` proves the newest dump with the newest main, or with the commit given, says which migrations \
                    ran, and deploys nothing.

                    `without <package ...>` is a release that keeps the product's own packages it names at what main \
                    holds and takes the newest of the others. A release that stopped on such a package prints this order. \
                    Its last lines say what is not in it.

                    `at <commit>` releases a pushed commit main holds, on the package list it records, and takes nothing newer.

                    `back <commit>` does the same for a commit older than the live one, as a way back; the database is not restored.

                    `update` names the commit to give `at`; `at` refuses a commit not on main, or one that lacks the live commit.

                    `founder [package ...]` is for Coen. An agent uses it for a release only when Coen asked for that \
                    release that way. It builds main's head on the pins main holds, or with the newest of the packages \
                    given, deploys it, checks its health, and goes back to the image before by itself when the live server \
                    does not answer. It does not update this command, does not check the image, ends \
                    an older release that is not deploying yet, and says what it skipped. The backup, its proof and the named \
                    migrations it does not skip: going back does not undo a migration.

                    `update` moves every package to its latest, resolves the web client's packages where the server names one, runs the \
                    server's tests beside a throwaway database, then builds the static Linux binary and the web client, makes the image of the tested commit, so that `at` that commit does not build it \
                    again, and only then records the pins on main, where the next release takes them. When the image cannot be made, it says so and records the \
                    pins all the same. As a release does, it keeps the newest three images besides the healthy ones and removes the older ones. When \
                    main moved meanwhile and its pins did not, it merges into the newer main, builds that and records it \
                    there; it runs the tests again only when Package.swift changed. It deploys nothing. Run it once on a day the server is released, and when a release stops because a \
                    package that is not the server's own is too old.

                    A server whose check names a replay has the image's own reading requests replayed on it after they answered, \
                    pass after pass; the server's resident memory and the statements that still run after requests were cut off \
                    are posted to a census, signed with the secret the login keychain keeps for it. The census judges them; a \
                    replay never stops a release.

                    A server that names a publication has the released image print its files after a healthy release, and \
                    commits and pushes those that changed to a second repository, with the token the login keychain \
                    keeps for it. When that fails, the log says so and the release stands.

                    `rollback` hands the last healthy image that does not run now to the application, at once: it ends a \
                    release that runs, and waits only while one hands its image over. It does not restore the database.

                    `dry-run` is a release that ends before the push: it makes and proves a backup and says what would be refused, \
                    and nothing is pushed, deployed or recorded.

                    Six orders move one schema to the database of another server. Each runs alone and may be run again. An \
                    add-on is named as the host names it, and a schema is one argument, in quotes when it holds a space.

                    `freeze <add-on> <schema>` makes every table of the schema refuse writes, with a text that says why, also \
                    after the command ended. Reads go on. `thaw <add-on> <schema>` undoes it. Neither guards against a change \
                    of the tables themselves, so migrate nothing meanwhile.

                    `move <add-on> <schema> to <add-on> <schema>` dumps a frozen schema into the folder `moves` in that of the \
                    backups, proves the dump by a restore in a scratch database on this machine, gives the copy its new name \
                    there, and builds it without the freeze in the target, whole or not at all. Then it compares the two. It \
                    refuses a source that takes writes and a target that holds a schema of that name, and never writes in the \
                    source. Owners, grants and extensions do not move: the target's user owns the copy, and a schema that \
                    needs an extension or another schema is refused at the proof. The rows go in small compressed \
                    pieces, each over its own connection and again when that breaks, at most thirty times. The target must offer \
                    the extension pgcrypto, which leaves again when the move ends, and its PostgreSQL is not older than \
                    pg_restore here.

                    `compare <add-on> <schema> with <add-on> <schema>` prints the rows and a digest of each table, the next \
                    value of each sequence, and how many columns, indexes, constraints and migrations each side has, and fails \
                    when anything differs.

                    `copy <add-on> <schema> to <add-on> <schema>` does what `move` does with a schema that goes on taking \
                    writes, for a rehearsal: it needs no freeze, and compares nothing, since the source may be ahead at once.

                    `rename <add-on> <schema> to <add-on> <schema>` gives a frozen schema another name in its own database.

                    The way back is a freeze of the new schema, a `rename` of the old one, which stays as it is and frozen, \
                    and a `move` the other way into the name that is free now, where the old server reads it.

                    Start `founder` and `rollback` as the program itself, `.build/debug/<name>` in the command's package, \
                    and without the machine's release lock, so that they wait for no build and no other release.

                    Each line, with the seconds of each step, is also written to one file in ~/Library/Logs/release, which \
                    the last line names. After a failure the line `failed:` names the step, and the errors stand above it. \
                    Needs docker running and logged in to the registry, the Clever CLI logged in and, for a server with a database, \
                    PostgreSQL's own programs and a PostgreSQL that runs on this machine.
                    """
            )
        }

        public static var schema: Command::Command.Schema.Definition<Self> {
            Command::Command.Schema.Definition<Self> {}
        }

        public mutating func run() async throws(Command::Command.Error) {}
    }
#endif
