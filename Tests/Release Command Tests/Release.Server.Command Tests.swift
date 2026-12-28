#if Command
    import Environment
    import File_System
    import File_System_Interface
    import Git
    import Git_Client
    import Process
    import Process_Interface
    @testable import Release_Command
    import Synchronization
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Command Tests` {
        @Test
        func `a release takes no arguments and refuses any`() throws {
            _ = try Release.Server.Command.parse([])
            #expect(throws: (any Swift.Error).self) { try Release.Server.Command.parse(["--force"]) }
        }

        @Test
        func `the help names the rollback`() {
            let help = Release.Server.Command.help.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            #expect(help.contains("`rollback`"))
            #expect(help.contains("only when Coen asked for that release that way"))
        }

        @Test
        func `the help says how to get past a broken pin, how often update runs, and the law on packages`() {
            let help = Release.Server.Command.help.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            #expect(help.contains("p=<server>-release; swift build --package-path $p || swift package update --package-path $p; swift run --package-path $p"))
            #expect(help.contains("Once the broken package is repaired, the same command runs again with no step by hand."))
            #expect(help.contains("Run it once on a day the server is released"))
            #expect(help.contains("A release moves only the server's own packages."))
            #expect(help.contains("`at <commit>`"))
            #expect(help.contains("`back <commit>`"))
        }

        @Test
        func `the first argument is the order, and founder takes the packages that may move`() {
            #expect(Release.Server.Command.order([]) == .release(.normal, migrating: []))
            #expect(Release.Server.Command.order(["dry-run"]) == .release(.dry, migrating: []))
            #expect(Release.Server.Command.order(["rollback"]) == .rollback)
            #expect(Release.Server.Command.order(["founder"]) == .release(.founder(newest: []), migrating: []))
            #expect(Release.Server.Command.order(["founder", "identity", "census"]) == .release(.founder(newest: ["identity", "census"]), migrating: []))
            #expect(Release.Server.Command.order(["founder", "--help"]) == nil)
            #expect(Release.Server.Command.order(["without", "coordination"]) == .release(.without(["coordination"]), migrating: []))
            #expect(Release.Server.Command.order(["without"]) == nil)
            #expect(Release.Server.Command.order(["update"]) == .update)
            #expect(Release.Server.Command.order(["update", "census"]) == nil)
            #expect(Release.Server.Command.order(["rollback", "now"]) == nil)
            let commit = Swift.String(repeating: "a1", count: 20)
            #expect(Release.Server.Command.order(["at", commit]) == Release.Server.Command.object(commit).map { .release(.at($0), migrating: []) })
            #expect(Release.Server.Command.order(["back", commit]) == Release.Server.Command.object(commit).map { .release(.back($0), migrating: []) })
            #expect(Release.Server.Command.object(commit) != nil)
            #expect(Release.Server.Command.order(["at"]) == nil)
            #expect(Release.Server.Command.order(["at", "main"]) == nil)
            #expect(Release.Server.Command.order(["at", commit, "now"]) == nil)
        }

        @Test
        func `an order names its migrations at its end, each as one argument, and only a release has them`() {
            let named: [Release.Server.Migration] = [.init("app.migrations: Version 2"), .init("app.migrations: Version 3")]
            let words = ["migrating"] + named.map(\.name)
            #expect(Release.Server.Command.order(words) == .release(.normal, migrating: named))
            #expect(Release.Server.Command.order(["dry-run"] + words) == .release(.dry, migrating: named))
            #expect(Release.Server.Command.order(["without", "json"] + words) == .release(.without(["json"]), migrating: named))
            for refused in [["migrating"], ["dry-run", "migrating"], ["migrating", ""], words + words, ["rollback"] + words, ["update"] + words, ["backup"] + words, ["restore"] + words] {
                #expect(Release.Server.Command.order(refused) == nil)
            }
        }

        @Test
        func `backup stands alone, and restore takes at most one commit`() {
            let commit = Swift.String(repeating: "ab", count: 20)
            #expect(Release.Server.Command.order(["backup"]) == .backup)
            #expect(Release.Server.Command.order(["backup", "now"]) == nil)
            #expect(Release.Server.Command.order(["restore"]) == .restore(nil))
            #expect(Release.Server.Command.order(["restore", commit]) == Release.Server.Command.object(commit).map { .restore($0) })
            #expect(Release.Server.Command.order(["restore", "main"]) == nil)
        }

        @Test
        func `the help says what a release needs`() {
            #expect(Release.Server.Command.help.contains("Clever CLI logged in"))
        }

        @Test
        func `a release clone is named as its repository, not as its product`() throws {
            #expect(Release.Server.Command.clone(of: try IETF.RFC.`3986`.URI("https://github.com/rule-works/rule-codes-host.git/")) == "rule-codes-host")
        }

        @Test
        func `a release clone fetches main by its full ref names`() throws {
            let main = try Release.Server.Source.main()
            #expect(main.branch.rawValue == "refs/heads/main")
            #expect(main.tracking.rawValue == "refs/remotes/origin/main")
        }

        @Test
        func `an updated command starts again from the folder its build names`() {
            #expect(
                Release.Server.Command.rebuilt(
                    "host-release/.build/out/Products/Debug/host-release",
                    in: "/r/host/host-release/.build/out/Products/Debug"
                ) == "/r/host/host-release/.build/out/Products/Debug/host-release"
            )
        }

        @Test
        func `a release builds with the server's own SDK, not any SDK for its triple`() throws {
            let toolchain = Release.Server.Toolchain(
                version: .init(major: 6, minor: 4, patch: 4),
                sdk: try .init("swift-6.4.4-RELEASE_static-linux-0.1.0"),
                bundle: try IETF.RFC.`3986`.URI("https://download.swift.org/static-sdk.artifactbundle.tar.gz"),
                checksum: try #require(NIST.FIPS.`180`.Digest(hex: Swift.String(repeating: "00", count: 32))),
                triple: try LLVM.Triple("x86_64-swift-linux-musl")
            )
            #expect(
                Release.Server.Builder.release(toolchain) == [
                    "build", "-c", "release", "--swift-sdk", "swift-6.4.4-RELEASE_static-linux-0.1.0", "--triple", "x86_64-swift-linux-musl",
                ]
            )
        }

        @Test
        func `the command's package is three folders above its main file`() {
            #expect(Release.Server.Command.package(of: "/r/host/host-release/Sources/host-release/main.swift") == "/r/host/host-release")
        }

        @Test
        func `the command reads which commit of rule-codes/release a resolution pins`() {
            let revision = Swift.String(repeating: "abc123", count: 7).prefix(40)
            let resolved = #"{"pins":[{"identity":"release","kind":"remoteSourceControl","location":"https://example.com/release","state":{"branch":"main","revision":"\#(revision)"}}],"version":3}"#
            #expect(Release.Server.Command.revision(in: resolved)?.rawValue == Swift.String(revision))
            #expect(Release.Server.Command.revision(in: nil) == nil)
        }

        @Test
        func `the command updates itself only when main of rule-codes/release moved from the commit it was built from`() throws {
            let a = try Git.Object.ID(Swift.String(repeating: "a1", count: 20))
            let b = try Git.Object.ID(Swift.String(repeating: "b1", count: 20))
            #expect(Release.Server.Command.current(built: a, head: a))
            #expect(!Release.Server.Command.current(built: a, head: b))
            #expect(!Release.Server.Command.current(built: a, head: nil))
            #expect(!Release.Server.Command.current(built: nil, head: a))
        }

        static func output(_ code: Int32, _ error: Swift.String = "") -> Process.Output {
            .init(status: .exited(code: code), stdout: [], stderr: Swift.Array(error.utf8))
        }

        static func updating(
            _ outputs: [Process.Output],
            only: [Swift.String] = [],
            fetched: Swift.Bool = false
        ) -> (output: Process.Output, runs: [[Swift.String]], removed: [Swift.String], waited: [Int]) {
            var left = outputs
            var runs: [[Swift.String]] = []
            var removed: [Swift.String] = []
            var waited: [Int] = []
            let output = Release.Server.Builder.update(
                only: only,
                caching: ["--cache-path", "/c"],
                fetch: { _ in fetched },
                run: {
                    runs.append($0)
                    return left.count > 1 ? left.removeFirst() : left[0]
                },
                remove: { removed.append($0.string) },
                wait: { waited.append($0) }
            )
            return (output, runs, removed, waited)
        }

        @Test
        func `packages fetched side by side are resolved without another fetch`() {
            let result = Self.updating([Self.output(0)], only: ["census"], fetched: true)
            #expect(result.runs == [["package", "--cache-path", "/c", "--disable-dependency-cache", "--skip-update", "update", "census"]])
        }

        @Test
        func `what does not resolve on the fetched packages is fetched by SwiftPM itself`() {
            let result = Self.updating([Self.output(1, "error: unknown package"), Self.output(0)], only: ["census"], fetched: true)
            #expect(result.runs.last == ["package", "--cache-path", "/c", "update", "census"])
            #expect(result.output.succeeded)
        }

        @Test(arguments: [true, false])
        func `an update that a signal ends is not tried again`(_ fetched: Swift.Bool) {
            let ended = Process.Output(status: .signaled(signal: 15))
            let result = Self.updating([ended, Self.output(0)], fetched: fetched)
            #expect(result.runs.count == 1)
            #expect(result.removed.isEmpty)
        }

        @Test
        func `the resources of the targets are copied under both names a build gives them, and nothing else`() throws {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let folder = Swift.String(program.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))
            defer { _ = program.run(["rm", "-r", folder]) }
            #expect(program.run(["mkdir", "-p", "\(folder)/bin/a.resources", "\(folder)/bin/b.bundle/texts", "\(folder)/bin/c.build", "\(folder)/to"]).succeeded)
            let copied = program.run(Release.Server.Builder.copying(from: try .init(validating: "\(folder)/bin"), to: try .init(validating: "\(folder)/to")))
            #expect(copied.succeeded)
            #expect(program.run(["ls", "\(folder)/to"]).output == "a.resources\nb.bundle\n")
        }

        @Test
        func `a name without a checkout does not keep the packages after it from being fetched, and a clone no checkout uses is removed`() throws {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let folder = Swift.String(program.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))
            defer { _ = program.run(["rm", "-r", folder]) }
            let package = try Path::Path(validating: folder)
            let made = program.run(
                [
                    "sh", "-ec",
                    """
                    for name in first last; do
                        git init --quiet "origin/$name"
                        git -C "origin/$name" -c user.name=invented -c user.email=invented@example.com commit --quiet --allow-empty -m "$name"
                        git clone --quiet --bare "$PWD/origin/$name" ".build/repositories/$name" 2> /dev/null
                        git clone --quiet "$PWD/.build/repositories/$name" ".build/checkouts/$name" 2> /dev/null
                    done
                    git clone --quiet --bare "$PWD/origin/first" ".build/repositories/first-unused" 2> /dev/null
                    """,
                ],
                in: package
            )
            #expect(made.succeeded)
            #expect(program.run(Release.Server.Builder.fetching(["first", "gone", "last"]), in: package).succeeded)
            for name in ["first", "last"] {
                #expect(program.run(["test", "-e", "\(folder)/.build/repositories/\(name)/FETCH_HEAD"]).succeeded, "\(name)")
            }
            #expect(program.run(["ls", "\(folder)/.build/repositories"]).output == "first\nlast\n")
        }

        @Test
        func `an update that meets network faults waits and tries again three times, and removes nothing`() {
            let result = Self.updating([Self.output(1, "error: Failed to connect to github.com port 443 after 75002 ms")])
            #expect(result.runs.count == 4)
            #expect(result.waited == [30, 60, 120])
            #expect(result.removed.isEmpty)
            #expect(!result.output.succeeded)
        }

        @Test
        func `a full update that fails for a reason that is not the network starts from nothing, and one of some packages does not`() {
            let fault = Self.output(1, "error: the package graph cannot be resolved")
            let full = Self.updating([fault, Self.output(0)])
            #expect(full.runs.count == 2)
            #expect(full.removed == [".build/workspace-state.json", ".build/checkouts", "Package.resolved"])
            let some = Self.updating([fault], only: ["census"])
            #expect(some.runs.count == 1)
            #expect(some.removed.isEmpty)
        }

        @Test
        func `the end of a failed program's words names its errors, once and without colour`() {
            let said = """
                \u{1B}[1m/s/A.swift:1:2: \u{1B}[0m\u{1B}[0;1;31merror: \u{1B}[0mno member 'x'
                /s/A.swift:1:2: error: no member 'x'
                error: SwiftCompile normal arm64 failed with a nonzero exit code. Command line: swiftc
                [3 / 4] product
                error: Build failed
                error: fatalError
                """
            #expect(Release.Server.Builder.tail(Self.output(1, said)) == "[3 / 4] product\nexit status 1\n/s/A.swift:1:2: error: no member 'x'")
        }

        @Test
        func `the end of a failed test run names the test that failed, however much was said after it`() {
            let failure = #"✘  Test "a page answers" recorded an issue at A Tests.swift:9:9: Expectation failed: found"#
            let said = ([failure] + (1...30).map { "[\($0) / 30] product" }).joined(separator: "\n")
            #expect(Release.Server.Builder.tail(Self.output(1, said)).hasSuffix("exit status 1\n\(failure)"))
        }

        @Test
        func `a ticket's file names its number and its phase`() {
            #expect(Release.Server.Queue.named("7")?.phase == .building)
            #expect(Release.Server.Queue.named("7.following")?.phase == .following)
            #expect(Release.Server.Queue.named("7.other") == nil)
            #expect(Release.Server.Queue.named(".DS_Store") == nil)
        }

        @Test
        func `the processes under a release are found, and none when its number belongs to another program now`() {
            let listed = """
                    1     0 /sbin/launchd
                   10     1 /b/host-release
                   11    10 /usr/bin/swift-build
                   12    11 /usr/bin/swiftc
                   20     1 host-release
                   30     1 /bin/zsh
                   31    30 /bin/ls
                """
            #expect(Set(Release.Server.Queue.beneath("10", whole: false, like: "20", in: listed)) == ["11", "12"])
            #expect(Set(Release.Server.Queue.beneath("10", whole: true, like: "20", in: listed)) == ["10", "11", "12"])
            #expect(Release.Server.Queue.beneath("30", whole: true, like: "20", in: listed).isEmpty)
        }

        @Test
        func `of two who move one ticket from the same phase, one does`() throws {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let made = program.run(["mktemp", "-d"])
            let folder = try #require(Path::Path(checking: Swift.String(made.output.trimming(where: \.isWhitespace))))
            defer { _ = program.run(["rm", "-r", folder.string]) }
            let queue = Release.Server.Queue.files(folder, program: program)
            let ticket = try #require(queue.take())
            #expect(queue.move(ticket, from: .building, to: .handing))
            #expect(!queue.move(ticket, from: .building, to: .stopped))
            #expect(!queue.stopped(ticket))
            #expect(queue.move(ticket, from: .handing, to: .following))
            #expect(queue.move(ticket, from: .following, to: .stopped))
            #expect(queue.stopped(ticket))
            let next = try #require(queue.take())
            #expect(queue.others(than: next).map(\.phase) == [.stopped])
            queue.give(back: ticket)
            #expect(queue.others(than: next).isEmpty)
        }

        @Test
        func `pins made on an older main are put on the newer one, which keeps its own changes`() throws {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let folder = try #require(Path::Path(checking: Swift.String(program.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))))
            defer { _ = program.run(["rm", "-r", folder.string]) }
            func shell(_ script: Swift.String) throws {
                let ran = program.run(["sh", "-ec", script], in: folder)
                try #require(ran.succeeded, "\(ran.error)")
            }
            try shell(
                """
                git init -q -b main work; cd work
                git config user.name t; git config user.email t@example.com
                echo old > Package.resolved; echo one > Package.swift
                git add -f .; git commit -qm one; git clone -q --bare . ../origin.git
                """
            )
            let clone = folder / ("clone" as Path::Path)
            let source = Release.Server.Source.git(
                Release.Server(
                    product: "product",
                    repository: try IETF.RFC.`3986`.URI("file://\(folder)/origin.git"),
                    image: try OCI.Distribution.Reference("ghcr.io/owner/product"),
                    health: try IETF.RFC.`3986`.URI("https://product.example/health"),
                    toolchain: try .static644,
                    platform: try OCI.Image.Platform("linux/amd64"),
                    database: nil
                ),
                clone: clone
            )
            let first = try source.prepare()
            try shell("cd clone; git config user.name t; git config user.email t@example.com; echo new > Package.resolved")
            let tested = try source.commit("pins")
            try shell("cd work; echo two > Package.swift; git commit -qam two; git push -q ../origin.git main")
            guard case .moved(let newer) = source.record(tested.id, over: first.head) else {
                Issue.record("main moved, and the record does not say so")
                return
            }
            let second = try source.prepare()
            #expect(second.head == newer)
            #expect(source.resolved(at: newer) == source.resolved(at: first.head))
            #expect(source.manifest(at: newer) != source.manifest(at: first.head))
            try source.join(tested.id, to: newer)
            try source.place(tested.id)
            let carried = try source.commit("pins")
            guard case .recorded = source.record(carried.id, over: newer) else {
                Issue.record("the pins were not recorded on the newer main")
                return
            }
            #expect(source.resolved(at: carried.id) == "new\n")
            #expect(source.manifest(at: carried.id) == "two\n")
        }

        @Test
        func `a clone of another repository is replaced by a fresh one, and a clone of this one is kept`() throws {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let folder = try #require(Path::Path(checking: Swift.String(program.run(["mktemp", "-d"]).output.trimming(where: \.isWhitespace))))
            defer { _ = program.run(["rm", "-rf", folder.string]) }
            let made = program.run(
                [
                    "sh", "-ec",
                    """
                    for name in old new; do
                      git init -q -b main $name; cd $name
                      git config user.name t; git config user.email t@example.com
                      echo $name > Package.swift; git add .; git commit -qm $name; cd ..
                    done
                    git clone -q "file://\(folder)/old" clone; touch clone/.git/kept
                    """,
                ],
                in: folder
            )
            try #require(made.succeeded, "\(made.error)")
            let clone = folder / ("clone" as Path::Path)
            let marker = clone / (".git/kept" as Path::Path)
            let refs = try Release.Server.Source.main()
            func exact(_ name: Swift.String) throws -> Release.Server.Checkout {
                try Release.Server.Source.exact("file://\(folder)/\(name)", refs, at: clone, Git.Client())
            }
            #expect(try exact("old").replaced == nil)
            #expect(File.System.Reading.system.exists(at: marker))
            #expect(try exact("new").replaced == "file://\(folder)/old")
            #expect(!File.System.Reading.system.exists(at: marker))
            #expect(Release.Server.Command.read(clone / ("Package.swift" as Path::Path)) == "new\n")
            #expect(try exact("new").replaced == nil)
        }

        @Test
        func `a network fault is told from a fault of the packages`() {
            #expect(Release.Server.Builder.network(Self.output(1, "fatal: unable to access 'https://github.com/rule-codes/x/': Could not resolve host: github.com")))
            #expect(Release.Server.Builder.network(Self.output(128, "error: RPC failed; curl 56 Recv failure: Connection reset by peer")))
            #expect(!Release.Server.Builder.network(Self.output(1, "error: Dependencies could not be resolved because 'x' depends on 'y'")))
        }

        @Test
        func `a release log is named for its clone, the time it began and its process, and the last line names it`() {
            let file = Release.Server.Command.Log.file(in: "/home/me/Library/Logs/release", clone: "rule-codes-host", seconds: 1_797_619_404, process: "4242")
            #expect(file == "/home/me/Library/Logs/release/rule-codes-host-1797619404-4242.log")
            #expect(Release.Server.Command.Log(file: file).named == "log: /home/me/Library/Logs/release/rule-codes-host-1797619404-4242.log")
            #expect(Release.Server.Command.Log(file: nil).named == "log: none was written")
        }

        @Test
        func `the search path adds the standard tool directories without duplicates`() {
            let path = Release.Server.Command.path(existing: "/usr/bin:/custom", home: "/home/me")
            #expect(path.map(\.string).joined(separator: ":") == "/usr/bin:/custom:/opt/homebrew/bin:/opt/homebrew/opt/postgresql@18/bin:/usr/local/bin:/home/me/.local/bin:/bin:/usr/sbin:/sbin")
        }

        @Test
        func `a program runs in a folder with the search path and its output is kept`() {
            let program = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let ran = program.run(["sh", "-c", "pwd; echo \"$PATH\"; echo said >&2; exit 3"], in: "/tmp")
            #expect(ran.status == .exited(code: 3))
            #expect(ran.output.contains("/tmp"))
            #expect(ran.output.contains("/usr/bin:/bin"))
            #expect(ran.cause.text == "said\n" + ran.output.trimmingSuffixWhitespace + "\nexit status 3")
        }

        @Test
        func `a release command that does not build after its update gets its pins back and says that it goes on`() {
            var events: [Swift.String] = []
            var said = ""
            let broken = Process.Output(status: .exited(code: 1), stderr: Swift.Array("error: no member".utf8))
            let built = Release.Server.Command.built(
                {
                    events.append("build")
                    return broken
                },
                renew: { events.append("renew") },
                restore: { events.append("restore") },
                say: { said += $0 }
            )
            #expect(!built.succeeded)
            #expect(events == ["build", "renew", "build", "restore"])
            #expect(said.contains("it goes on as it was built before"))
        }

        @Test
        func `each failure says what was left behind`() throws {
            #expect(Release.Server.Failure.unstarted(commit: nil, said: "").reason.contains("what ran before still runs"))
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product:new")
            #expect(Release.Server.Failure.unbuilt("error: x").step == "the Linux build failed; nothing was pushed")
            #expect(Release.Server.Failure.undeployed(deployment: "d", state: "FAIL", image: image, previous: nil).step.contains("in state FAIL"))
            #expect(Release.Server.Failure.replaced("ticket 3").reason == "replaced by ticket 3")
        }

        static let image = "ghcr.io/owner/product@\(Tools.digest)"

        @Test
        func `an order that is carried out ends with 0 and says nothing more`() async throws {
            let machine = try Tools.machine(healthy: [.init(Self.image)])
            let server = try Tools.server()
            for order in [Release.Server.Command.Order.rollback, .update, .release(.normal, migrating: [])] {
                let ended = await Release.Server.Command.carried(out: order, by: server, on: machine)
                #expect(ended == (0, nil))
            }
        }

        @Test
        func `a release that kept a package back says so at its end`() async throws {
            let ended = await Release.Server.Command.carried(out: .release(.without(["json"]), migrating: []), by: try Tools.server(own: ["json"]), on: try Tools.machine())
            #expect(ended == (0, "released WITHOUT the newest json, as ordered"))
        }

        @Test
        func `an order that fails ends with 1, its cause and the step that failed`() async throws {
            let server = try Tools.server()
            for (order, cause) in [
                (Release.Server.Command.Order.rollback, Release.Server.Failure.unkept),
                (.backup, .unsaved("the release of product states that it has no database")),
                (.restore(nil), .unrestored("the release of product states that it has no database")),
            ] {
                let ended = await Release.Server.Command.carried(out: order, by: server, on: try Tools.machine())
                #expect(ended == (1, "error: \(cause.reason)\nfailed: \(cause.step)"))
            }
        }

        @Test
        func `an update whose pins main refuses ends with 1`() async throws {
            let ended = await Release.Server.Command.carried(out: .update, by: try Tools.server(), on: try Tools.machine(record: .refused(.init("no"))))
            #expect(ended == (1, "error: the tested pins were not recorded on main"))
        }

        @Test
        func `a dry run and a release that another replaced are no failure`() async throws {
            let server = try Tools.server()
            let dry = await Release.Server.Command.carried(out: .release(.dry, migrating: []), by: server, on: try Tools.machine())
            #expect(dry.code == 0)
            #expect(dry.words?.hasPrefix("not released: stopped before the push: ") == true)
            let replaced = await Release.Server.Command.carried(out: .release(.normal, migrating: []), by: server, on: try Tools.machine(stopped: true))
            #expect(replaced == (0, "not released: replaced by a rollback or a founder release that was started after it"))
        }

        @Test
        func `words that are no order end the command, with 0 only for the help`() {
            #expect(Release.Server.Command.refused(["--help"]) == 0)
            #expect(Release.Server.Command.refused(["--force"]) == 64)
            #expect(Release.Server.Command.refused(["--"]) == 64)
        }

        @Test
        func `the command ends with the code of its order`() async {
            await #expect(processExitsWith: .exitCode(1)) {
                let tools = Tools()
                try Environment.write("HOME", to: tools.folder.string)
                await Release.Server.Command.main(arguments: ["backup"], try Tools.given(), services: { _ in Tools.services })
            }
            await #expect(processExitsWith: .exitCode(1)) {
                try Environment.write.unset("HOME")
                await Release.Server.Command.main(arguments: ["backup"], try Tools.given(), services: { _ in Tools.services })
            }
            await #expect(processExitsWith: .exitCode(1)) {
                await Release.Server.Command.main(arguments: ["backup"], try Tools.unnamed(), services: { _ in Tools.services })
            }
            await #expect(processExitsWith: .exitCode(64)) {
                await Release.Server.Command.main(arguments: ["rollback", "now"], try Tools.given(), services: { _ in Tools.services })
            }
        }

        @Test
        func `a repository that names nothing has no clone, and no release`() throws {
            let server = try Tools.server(repository: "https://github.com/")
            #expect(Release.Server.Command.clone(of: server.repository) == nil)
            let tools = Tools()
            #expect(throws: Release.Server.Cause("https://github.com/ names no repository to clone")) {
                _ = try Release.Server.Command.machine(for: server, home: tools.folder, program: tools.program(), services: { _ in Tools.services })
            }
        }

        @Test
        func `the toolchain of the server's version is used when it is installed, and else the machine's`() throws {
            let tools = Tools()
            let version = try Tools.server().toolchain.version
            #expect(Release.Server.Command.swift(version, home: tools.folder) == "/usr/bin/swift")
            let installed = "Library/Developer/Toolchains/swift-6.4.4-RELEASE.xctoolchain/usr/bin/swift"
            try tools.write(installed, "")
            #expect(Release.Server.Command.swift(version, home: tools.folder) == (try tools.path(installed)))
        }

        @Test
        func `a file that cannot be written says which`() throws {
            let tools = Tools()
            try tools.write("file", "")
            let path = try tools.path("file/under")
            let cause = #expect(throws: Release.Server.Cause.self) { try Release.Server.Command.write("text", path) }
            #expect(cause?.text.hasPrefix("\(path) was not written: ") == true)
        }

        static func shown(_ ended: ExitTest.Result?) throws -> Swift.String { Swift.String(decoding: try #require(ended).standardOutputContent, as: UTF8.self) }

        @Test
        func `words that are no order are answered with the help, or with what is wrong with them`() async throws {
            let help = await #expect(processExitsWith: .exitCode(0), observing: [\.standardOutputContent]) {
                Release.Server.Command.end(Release.Server.Command.refused(["--help"]), nil, .init(file: nil))
            }
            #expect(try Self.shown(help).contains(Release.Server.Command.help))
            let option = await #expect(processExitsWith: .exitCode(64), observing: [\.standardOutputContent]) {
                Release.Server.Command.end(Release.Server.Command.refused(["--force"]), nil, .init(file: nil))
            }
            #expect(try Self.shown(option).contains("--force"))
            let nothing = await #expect(processExitsWith: .exitCode(64), observing: [\.standardOutputContent]) {
                Release.Server.Command.end(Release.Server.Command.refused(["--"]), nil, .init(file: nil))
            }
            #expect(try Self.shown(nothing).contains("error: -- names no order of a release\n"))
        }
    }

    extension Swift.String {
        fileprivate var trimmingSuffixWhitespace: Swift.String {
            Swift.String(self.reversed().drop { $0.isWhitespace }.reversed())
        }
    }
#endif
