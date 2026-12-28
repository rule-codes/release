#if Command
    import Process
    import Process_Interface
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Tools Tests` {
        static let address = "postgres://me:invented@db.example/data"

        @Test
        func `a program that fails gives what it said`() {
            let tools = Tools()
            tools.answer("mkdir", Tools.output(1, error: "no folder"))
            #expect(throws: Release.Server.Cause("no folder\nexit status 1")) { try Release.Server.Tools(program: tools.program()).run(["mkdir", "x"]) }
        }

        @Test
        func `a program at a database is named without its arguments, whether it fails in silence or does not start`() throws {
            let address = try Release.Server.Database.Address(Self.address)
            let silent = Release.Server.Tools(program: .init(running: .init { _ throws(Process.Error) in Tools.output(2) }, path: []))
            let arguments = ["sh", "-c", #"umask 077; exec "$@""#, "sh", "pg_dump", "--file", "x"]
            #expect(throws: Release.Server.Cause("pg_dump failed: exit status 2")) { try silent.run(arguments, at: address) }
            let missing = Release.Server.Tools(program: .init(running: .init { _ throws(Process.Error) in throw .executableNotFound("x") }, path: []))
            #expect(throws: Release.Server.Cause("dropdb could not be started")) { try missing.run(["dropdb", "copy"], at: address) }
        }
    }
#endif
