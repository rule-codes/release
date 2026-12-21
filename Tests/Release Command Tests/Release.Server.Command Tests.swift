#if Command
    import Environment
    import Git
    import Process
    import Process_Interface
    import Release_Clever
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
            #expect(Release.Server.Command.help.contains("`rollback`"))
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
                checksum: try #require(NIST.FIPS.`180`.`4`.Digest(hex: Swift.String(repeating: "00", count: 32))),
                triple: try LLVM.Triple("x86_64-swift-linux-musl")
            )
            #expect(
                Release.Server.Builder.release(toolchain) == [
                    "build", "-c", "release", "--swift-sdk", "swift-6.4.4-RELEASE_static-linux-0.1.0", "--triple", "x86_64-swift-linux-musl",
                ]
            )
        }

        @Test
        func `the host's deployments are read by the application's id, from no folder`() throws {
            // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
            let seen = Mutex<[Process.Spawn.Configuration]>([])
            let program = Release.Program(
                running: .init { input throws(Process.Error) in
                    seen.withLock { $0.append(input.configuration) }
                    return Process.Output(status: .exited(code: 0), stdout: Swift.Array("[]".utf8), stderr: [])
                },
                path: ["/usr/bin"]
            )
            let host = Release.Server.Host.clever(
                .init(id: "app_1", name: "a"),
                folder: "/no/such/folder",
                program: program,
                write: { _, _ throws(Release.Server.Cause) in },
                read: { _ in nil }
            )
            #expect(try host.deployments().isEmpty)
            let configuration = try #require(seen.withLock { $0.first })
            #expect(configuration.directory == nil)
            #expect(configuration.arguments.suffix(5) == ["activity", "--app", "app_1", "--format", "json"])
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

        static func output(_ code: Int32, _ error: Swift.String = "") -> Release.Program.Output {
            .init(status: .exited(code: code), output: "", error: error)
        }

        static func updating(
            _ outputs: [Release.Program.Output],
            only: [Swift.String] = []
        ) -> (output: Release.Program.Output, runs: Int, removed: [Swift.String], waited: [Int], said: [Swift.String]) {
            var left = outputs
            var runs = 0
            var removed: [Swift.String] = []
            var waited: [Int] = []
            var said: [Swift.String] = []
            let output = Release.Server.Builder.update(
                only: only,
                run: { _ in
                    runs += 1
                    return left.count > 1 ? left.removeFirst() : left[0]
                },
                remove: { removed.append($0.string) },
                wait: { waited.append($0) },
                say: { said.append($0) }
            )
            return (output, runs, removed, waited, said)
        }

        @Test
        func `an update that succeeds runs once`() {
            let result = Self.updating([Self.output(0)])
            #expect(result.runs == 1)
            #expect(result.removed.isEmpty)
        }

        @Test
        func `an update that meets network faults waits and tries again three times, says so, and removes nothing`() {
            let fault = Self.output(1, "error: Failed to connect to github.com port 443 after 75002 ms: Couldn't connect to server")
            let result = Self.updating([fault])
            #expect(result.runs == 4)
            #expect(result.waited == [30, 60, 120])
            #expect(result.said.count == 3)
            #expect(result.removed.isEmpty)
            #expect(!result.output.succeeded)
        }

        @Test
        func `an update that a second try repairs keeps the clones`() {
            let result = Self.updating([Self.output(1, "error: Operation too slow"), Self.output(0)])
            #expect(result.runs == 2)
            #expect(result.waited == [30])
            #expect(result.removed.isEmpty)
            #expect(result.output.succeeded)
        }

        @Test
        func `a full update that fails twice for a reason that is not the network starts from nothing`() {
            let fault = Self.output(1, "error: the package graph cannot be resolved")
            let result = Self.updating([fault, fault, Self.output(0)])
            #expect(result.runs == 3)
            #expect(result.removed == [".build/workspace-state.json", ".build/checkouts", "Package.resolved"])
            #expect(result.output.succeeded)
        }

        @Test
        func `an update of some packages never removes the clones`() {
            let fault = Self.output(1, "error: the package graph cannot be resolved")
            let result = Self.updating([fault, fault], only: ["census"])
            #expect(result.runs == 2)
            #expect(result.removed.isEmpty)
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
        func `the tests see the user and the test database of this machine, but never a password`() {
            let values = ["USER": "coen", "POSTGRES_DB": "test", "POSTGRES_PASSWORD": "secret"]
            let testing = Release.Server.Command.testing { values[$0] }
            #expect(testing.count == 2)
            #expect(testing[Environment.Name(rawValue: "USER")!] == "coen")
            #expect(testing[Environment.Name(rawValue: "POSTGRES_DB")!] == "test")
        }

        @Test
        func `the search path adds the standard tool directories without duplicates`() {
            let path = Release.Server.Command.path(existing: "/usr/bin:/custom", home: "/home/me")
            #expect(path.map(\.string).joined(separator: ":") == "/usr/bin:/custom:/opt/homebrew/bin:/usr/local/bin:/home/me/.local/bin:/bin:/usr/sbin:/sbin")
        }

        @Test
        func `a program runs in a folder with the search path and its output is kept`() {
            let program = Release.Program(running: .spawn, path: ["/usr/bin", "/bin"])
            let ran = program.run(["sh", "-c", "pwd; echo \"$PATH\"; echo said >&2; exit 3"], in: "/tmp")
            #expect(ran.status == .exited(code: 3))
            #expect(ran.output.contains("/tmp"))
            #expect(ran.output.contains("/usr/bin:/bin"))
            #expect(ran.cause.text == "said\n" + ran.output.trimmingSuffixWhitespace + "\nexit status 3")
        }

        @Test
        func `Clever's activity is read as deployments: OK runs, WIP deploys, any other state stopped it`() throws {
            let c1 = try Git.Object.ID(Swift.String(repeating: "c1", count: 20))
            let c2 = try Git.Object.ID(Swift.String(repeating: "c2", count: 20))
            let c3 = try Git.Object.ID(Swift.String(repeating: "c3", count: 20))
            let activity = """
                [{"uuid":"deployment_1","date":1,"state":"OK","action":"DEPLOY","commit":"\(c1)","cause":"Git"},
                 {"uuid":"deployment_2","date":2,"state":"FAIL","action":"DEPLOY","commit":"\(c2)","cause":"Git"},
                 {"uuid":"deployment_3","date":3,"state":"WIP","action":"DEPLOY","commit":"\(c3)","cause":"Git"}]
                """
            #expect(
                Release.Server.Host.Clever.deployments(in: activity) == [
                    .init(id: "deployment_1", commit: c1, state: .running),
                    .init(id: "deployment_2", commit: c2, state: .failed("FAIL")),
                    .init(id: "deployment_3", commit: c3, state: .working),
                ]
            )
            #expect(Release.Server.Host.Clever.deployments(in: "Error: not logged in") == nil)
        }

        @Test
        func `the deploy repository names the image by its digest`() throws {
            let application = Release.Server.Host.Clever(id: "app_1", name: "product")
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product@sha256:" + Swift.String(repeating: "ab", count: 32))
            let dockerfile = application.dockerfile(image)
            #expect(Release.Server.Host.Clever.image(in: dockerfile) == image)
        }

        @Test
        func `each failure says what was left behind`() throws {
            #expect(Release.Server.Failure.unstarted(commit: nil, said: "").reason.contains("what ran before still runs"))
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product:new")
            #expect(Release.Server.Failure.unhealthy(image: image, previous: nil, answer: "503").reason.contains("stays deployed"))
            #expect(Release.Server.Failure.replaced("ticket 3").reason == "replaced by ticket 3")
        }
    }

    extension Swift.String {
        fileprivate var trimmingSuffixWhitespace: Swift.String {
            Swift.String(self.reversed().drop { $0.isWhitespace }.reversed())
        }
    }
#endif
