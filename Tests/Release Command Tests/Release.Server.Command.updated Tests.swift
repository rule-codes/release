#if Command
    import Git
    import Process
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Command.updated Tests` {
        static let other = Swift.String(repeating: "a1", count: 20)

        let tools: Tools
        let head: Swift.String

        init() throws {
            tools = Tools()
            let made = Tools.shell.run(
                [
                    "sh", "-ec",
                    """
                    git init -q -b main release; cd release
                    git config user.name t; git config user.email t@example.com; git config commit.gpgsign false
                    echo one > file; git add .; git commit -qm one; git rev-parse HEAD
                    """,
                ],
                in: tools.folder
            )
            try #require(made.succeeded, "\(made.error)")
            head = Swift.String(made.output.trimming(where: \.isWhitespace))
            tools.answer("sh -c", Tools.output())
        }

        func pins(_ revision: Swift.String) -> Swift.String { Tools.pins(["release": revision], at: "file://\(tools.folder)") }

        func log() throws -> Swift.String {
            try #require(try tools.text("log")).split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.hasPrefix("time: ") ? line.split(separator: " ").prefix { $0 != "took" }.joined(separator: " ") + " took" : Swift.String(line) }
                .joined(separator: "\n")
        }

        func update(logging: Bool = true, _ act: @escaping @Sendable (Swift.String) -> Void = { _ in }) throws -> Int32? {
            let log = Release.Server.Command.Log.opened(logging ? try tools.path("log") : nil, continuing: false)
            return Release.Server.Command.update(package: tools.folder, swift: "/tools/bin/swift", home: "/home/me", program: tools.program(act), log: log)
        }

        @Test
        func `a command built from main's head runs as it is`() throws {
            try tools.write("Package.resolved", pins(head))
            #expect(try update() == nil)
            #expect(tools.ran.isEmpty)
            #expect(
                try log() == """
                    the release command is built from main's head of rule-codes/release, \(head.prefix(7)); it does not update itself
                    time: the release command's own update took

                    """
            )
        }

        @Test
        func `a command that cannot move goes on as it was built`() throws {
            try tools.write("Package.resolved", pins(Self.other))
            tools.answer("sh -c", Tools.output(1))
            tools.answer("/tools/bin/swift package", Tools.output(1, error: "error: Could not resolve host: github.com"))
            #expect(try update() == nil)
            let log = try log()
            #expect(log.contains("the release command could not update itself; it runs as it was built"))
            #expect(log.hasSuffix("\ntime: the release command's own update took\n"))
        }

        @Test
        func `an update that moves nothing builds nothing`() throws {
            try tools.write("Package.resolved", pins(Self.other))
            #expect(try update() == nil)
            #expect(!tools.ran.contains { $0.hasPrefix("/tools/bin/swift build") })
            #expect(try log() == "time: the release command's own update took\n")
        }

        @Test
        func `a moved command that builds runs again, and its exit is the exit`() throws {
            try tools.write("Package.resolved", Tools.pins([:]))
            tools.answer("RELEASE_COMMAND_UPDATED=1", Tools.output(3))
            tools.answer("/tools/bin/swift build", Tools.output(0, "/rebuilt/bin\n"))
            let moved = pins(head)
            let code = try update { [tools] line in
                if line.hasPrefix("/tools/bin/swift package") { tools.put("Package.resolved", moved) }
            }
            #expect(code == 3)
            #expect(tools.ran.last?.hasPrefix("RELEASE_COMMAND_UPDATED=1 RELEASE_COMMAND_LOG=\(tools.folder)/log /rebuilt/bin/") == true)
            #expect(
                try log() == """
                    rule-codes/release moved from nothing to \(head.prefix(7)); the release command builds itself again
                    time: the release command's own update and build took

                    """
            )

            try tools.write("Package.resolved", pins(Self.other))
            let quiet = try update(logging: false) { [tools] line in
                if line.hasPrefix("/tools/bin/swift package") { tools.put("Package.resolved", moved) }
            }
            #expect(quiet == 3)
            #expect(tools.ran.last?.hasPrefix("RELEASE_COMMAND_UPDATED=1 /rebuilt/bin/") == true)
        }

        @Test
        func `a moved command that does not build gets its pins back, and goes on`() throws {
            let before = pins(Self.other)
            let moved = pins(head)
            try tools.write("Package.resolved", before)
            tools.answer("/tools/bin/swift build", Tools.output(1, error: "error: no member"))
            tools.answer(
                "/tools/bin/swift package --cache-path /home/me/Library/Caches/rule-codes-release --disable-dependency-cache --skip-update update",
                Tools.output(1, error: "error: unresolvable")
            )
            tools.answer("/tools/bin/swift package --cache-path /home/me/Library/Caches/rule-codes-release update", Tools.output(1, error: "error: unresolvable"))
            tools.answer("/tools/bin/swift package --cache-path /home/me/Library/Caches/rule-codes-release --disable-dependency-cache --skip-update update release", Tools.output())
            let code = try update { [tools] line in
                if line.hasSuffix("update release") { tools.put("Package.resolved", moved) }
            }
            #expect(code == nil)
            #expect(try tools.text("Package.resolved") == before)
            let log = try #require(try tools.text("log"))
            #expect(log.contains("the release command did not build with only rule-codes/release moved, so every package it uses moves:\nexit status 1\nerror: no member"))
            #expect(log.contains("WARNING: the release command did not build on the new rule-codes/release:\nexit status 1\nerror: no member"))
            #expect(log.contains("own update, which failed, took"))
        }

        @Test
        func `a build that a signal ended, or that names no folder, ends the command`() throws {
            let moved = pins(head)
            for (output, words) in [
                (Process.Output(status: .signaled(signal: 15)), "error: a signal ended the build of the release command"),
                (Tools.output(), "error: swift build names no folder of the rebuilt release command"),
            ] {
                try tools.write("Package.resolved", pins(Self.other))
                tools.answer("/tools/bin/swift build", output)
                let code = try update { [tools] line in
                    if line.hasSuffix("update release") { tools.put("Package.resolved", moved) }
                }
                #expect(code == 1)
                #expect(try tools.text("log")?.contains(words) == true)
            }
        }

        @Test
        func `a program that a signal ended exits as a shell says it`() {
            #expect(Release.Server.Command.code(.exited(code: 3)) == 3)
            #expect(Release.Server.Command.code(.signaled(signal: 15)) == 143)
            #expect(Release.Server.Command.code(.stopped(signal: 19)) == 147)
            #expect(Release.Server.Command.code(.signaled(signal: .max)) == 255)
        }

        @Test
        func `a program without a folder of its own is started by its name`() {
            #expect(Release.Server.Command.rebuilt("/", in: "/rebuilt/bin") == "/")
        }

        @Test
        func `main's head is not known without pins, without a pin of the command, or without its repository`() throws {
            #expect(Release.Server.Command.head(of: pins(head))?.rawValue == head)
            #expect(Release.Server.Command.head(of: nil) == nil)
            #expect(Release.Server.Command.head(of: "no pins") == nil)
            #expect(Release.Server.Command.head(of: Tools.pins(["json": Self.other])) == nil)
            #expect(Release.Server.Command.head(of: Tools.pins(["release": Self.other], at: "file://\(tools.folder)/none")) == nil)
        }

        @Test
        func `a moved command that does not know its own program ends`() throws {
            try tools.write("Package.resolved", pins(Self.other))
            let moved = pins(head)
            let log = Release.Server.Command.Log.opened(try tools.path("log"), continuing: false)
            let program = tools.program { [tools] line in
                if line.hasSuffix("update release") { tools.put("Package.resolved", moved) }
            }
            let code = Release.Server.Command.update(package: tools.folder, swift: "/tools/bin/swift", home: "/home/me", program: program, log: log, arguments: [])
            #expect(code == 1)
            #expect(try tools.text("log")?.contains("error: the release command does not know its own program") == true)
        }

        @Test
        func `a command that had no pins gets none back, and pins that cannot be put back are said`() throws {
            let moved = pins(head)
            tools.answer("/tools/bin/swift build", Tools.output(1, error: "error: no member"))
            let first = try update { [tools] line in
                if line.hasPrefix("/tools/bin/swift package") { tools.put("Package.resolved", moved) }
            }
            #expect(first == nil)
            #expect(try tools.text("Package.resolved") == moved)

            try tools.write("Package.resolved", pins(Self.other))
            let second = try update { [tools] line in
                if line.hasSuffix("update release") { tools.put("Package.resolved", moved) }
                guard line.hasPrefix("/tools/bin/swift build") else { return }
                _ = Tools.shell.run(["sh", "-c", "rm -rf Package.resolved; mkdir -p Package.resolved/taken"], in: tools.folder)
            }
            #expect(second == nil)
            #expect(try tools.text("log")?.contains("the pins of the release command were not put back:\n") == true)
        }
    }
#endif
