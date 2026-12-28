#if Command
    import Command
    import Keychain
    import Process
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Machine Tests` {
        static let image = "ghcr.io/owner/product@\(Tools.digest)"

        let tools = Tools()

        func machine(folder: Path::Path? = nil) throws -> Release.Server.Machine {
            try Release.Server.Command.machine(
                for: Tools.server(folder: folder),
                home: tools.folder,
                program: tools.program(),
                log: .init(file: tools.path("log")),
                services: { _ in Tools.services }
            )
        }

        @Test
        func `the product's services are made from the release clone, the deploy folder beside it, and the files of the release`() throws {
            var made: Release.Server.Command.Workspace?
            _ = try Release.Server.Command.machine(
                for: Tools.server(folder: "host"),
                home: tools.folder,
                program: tools.program(),
                services: {
                    made = $0
                    return Tools.services
                }
            )
            let workspace = try #require(made)
            #expect(workspace.package == (try tools.path("Library/Caches/product/host")))
            #expect(workspace.deploy == (try tools.path("Library/Caches/product.deploy")))
            let file = try tools.path("written")
            try workspace.write("text", file)
            #expect(workspace.read(file) == "text")
        }

        @Test
        func `what the builder says goes to the log of the release, in the server's folder of the clone`() async throws {
            let machine = try machine(folder: "host")
            tools.answer("sh -c", Tools.output(1))
            tools.answer("/usr/bin/swift package", Tools.output(1, error: "error: Could not resolve host: x"))
            #expect(throws: Release.Server.Cause.self) { try machine.builder.resolve(only: []) }
            machine.log("after it")
            let log = try #require(try tools.text("log"))
            #expect(log.hasPrefix("the packages were not fetched side by side"))
            #expect(log.hasSuffix("after it\n"))
            let before = machine.elapsed()
            await machine.pause(.milliseconds(20))
            #expect(machine.elapsed() - before >= .milliseconds(20))
        }

        @Test
        func `a publication without its token in the login keychain publishes nothing`() throws {
            let publication = Release.Server.Publication(
                repository: try .init("https://github.com/owner/texts"),
                files: [],
                subject: [],
                token: .init(service: "rule-codes-release-tests-no-such-item", account: "none")
            )
            #expect(try machine().publisher.publish([:], subject: "x", to: publication) == .tokenless)
        }

        @Test
        func `a release asks the login keychain for its secrets`() throws {
            let item = Keychain.Item(service: "rule-codes-release-tests-no-such-item", account: "none")
            #expect(try machine().secret(item) == nil)
        }

        @Test
        func `the standard tool directories are searched when no search path is set`() {
            #expect(Release.Server.Command.path(existing: nil, home: "/home/me").first == "/opt/homebrew/bin")
        }

        @Test
        func `the parsed command does nothing by itself, since its main releases`() async throws {
            var command = try Release.Server.Command.parse([])
            try await command.run()
            #expect(command == Release.Server.Command())
        }

        @Test(arguments: [Swift.Duration.seconds(3600), .seconds(Int64.max), .init(attoseconds: .max)])
        func `a pause of any length ends at once when its release is cancelled`(_ duration: Swift.Duration) async throws {
            let machine = try machine()
            let pause = Task { await machine.pause(duration) }
            pause.cancel()
            await pause.value
            #expect(machine.elapsed() < .seconds(3600))
        }

        @Test
        func `a pause of less than nothing is none`() async throws {
            let machine = try machine()
            await machine.pause(.init(attoseconds: .min))
            #expect(machine.elapsed() < .seconds(3600))
        }
    }
#endif
