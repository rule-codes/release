#if Command
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Command.Log Tests` {
        typealias Log = Release.Server.Command.Log

        @Test
        func `each line is written to the log, which a command that runs again goes on with`() throws {
            let tools = Tools()
            let file = try tools.path("logs/release.log")
            Log.opened(file, continuing: false)("one")
            Log.opened(file, continuing: true)("two")
            #expect(try tools.text("logs/release.log") == "one\ntwo\n")
            Log.opened(file, continuing: false)("three")
            #expect(try tools.text("logs/release.log") == "three\n")
        }

        @Test
        func `a log that cannot be made or written stops nothing`() throws {
            let tools = Tools()
            try tools.write("file", "")
            let log = Log.opened(try tools.path("file/release.log"), continuing: false)
            #expect(log.file == nil)
            log("said only here")
            Log(file: try tools.path("no/such/folder.log"))("said only here")
        }

        @Test
        func `a release logs in the library, or where the command before it logged`() throws {
            let tools = Tools()
            let server = try Tools.server()
            let fresh = Release.Server.Command.log(for: server, home: tools.folder, continuing: nil)
            #expect(fresh.file?.string.hasPrefix("\(tools.folder)/Library/Logs/release/product-") == true)
            let continued = Release.Server.Command.log(for: server, home: tools.folder, continuing: "\(tools.folder)/before.log")
            #expect(continued.file == (try tools.path("before.log")))
        }

        @Test
        func `each line is shown too, with what kept it from the log, and the last line names the log`() async throws {
            let ended = await #expect(processExitsWith: .exitCode(3), observing: [\.standardOutputContent]) {
                let tools = Tools()
                try tools.write("file", "")
                let none = Log.opened(try tools.path("file/release.log"), continuing: false)
                Log(file: try tools.path("no/folder.log"))("one")
                Release.Server.Command.end(3, "two", none)
            }
            let lines = Swift.String(decoding: try #require(ended).standardOutputContent, as: UTF8.self).split(separator: "\n").map(Swift.String.init)
            let first = try #require(lines.firstIndex { $0.hasPrefix("the release log ") && $0.contains("file/release.log was not made; this release logs only here: ") })
            let shown = lines[first...].dropFirst()
            #expect(shown.first == "one")
            #expect(shown.dropFirst().first?.contains("no/folder.log was not written: ") == true)
            #expect(shown.dropFirst(2).prefix(2) == ["two", "log: none was written"])
        }
    }
#endif
