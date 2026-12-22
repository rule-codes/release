#if Command
    import Command
    import Process
    import Release_Clever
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
                on: .init(id: "app_1", name: "product"),
                home: tools.folder,
                program: tools.program(),
                log: .init(file: tools.path("log"))
            )
        }

        @Test
        func `an image is handed to the host as one commit of its deploy repository`() throws {
            let machine = try machine()
            let image = try OCI.Distribution.Reference(Self.image)
            #expect(machine.host.running() == nil)
            _ = Tools.shell.run(["mkdir", "-p", "\(tools.folder)/Library/Caches/product.deploy"])
            let repository = "\(tools.folder)/Library/Caches/product.deploy"
            #expect(
                Tools.shell.run(
                    ["sh", "-ec", "git init -q -b main; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false"],
                    in: try .init(validating: repository)
                ).succeeded
            )
            tools.answer("clever deploy", Tools.output(0, "deployment started"))
            let handed = try machine.host.deploy(image)
            #expect(handed.said.contains("deployment started"))
            #expect(machine.host.running() == image)
            #expect(Tools.shell.run(["git", "-C", repository, "log", "--format=%s"]).output == "Deploy \(image)\n")
            #expect(tools.ran.contains("clever link app_1 --alias product"))
            tools.answer("clever deploy", Tools.output(1, error: "refused"))
            let again = try machine.host.deploy(image)
            #expect(again.commit == handed.commit)
            #expect(again.said.hasSuffix("exit status 1"))
        }

        @Test
        func `a host that is not logged in lists no deployments and links nothing`() throws {
            let machine = try machine()
            tools.answer("clever", Tools.output(1, error: "not logged in"))
            #expect(throws: Release.Server.Cause("not logged in\nexit status 1")) { try machine.host.deployments() }
            #expect(throws: Release.Server.Cause("not logged in\nexit status 1")) { try machine.host.deploy(.init(Self.image)) }
            tools.answer("clever activity", Tools.output(0, "Error"))
            #expect(throws: Release.Server.Cause.self) { try machine.host.deployments() }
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
            await machine.pause(.milliseconds(1))
            #expect(machine.elapsed() > before)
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
        func `the standard tool directories are searched when no search path is set`() {
            #expect(Release.Server.Command.path(existing: nil, home: "/home/me").first == "/opt/homebrew/bin")
        }

        @Test
        func `the parsed command does nothing by itself, since its main releases`() async throws {
            var command = try Release.Server.Command.parse([])
            try await command.run()
            #expect(command == Release.Server.Command())
        }
    }
#endif
