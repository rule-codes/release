#if Command
    import Kernel
    import Process
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Queue Tests` {
        @Test
        func `an older release is ended with the programs it runs`() throws {
            let tools = Tools()
            let sleeping = Tools.shell.run(["sh", "-c", "sleep 60 >/dev/null 2>&1 & echo $!"]).output.trimming(where: \.isWhitespace)
            let own = "\(Kernel.Process.current)"
            tools.answer("ps", Tools.output(0, "\(own) 1 /b/release\n999999 1 /b/release\n\(sleeping) 999999 /bin/sleep\n"))
            let queue = Release.Server.Queue.files(tools.folder, program: tools.program())
            queue.end(.init(number: 1, process: nil), whole: false)
            #expect(tools.ran.isEmpty)
            queue.end(.init(number: 1, process: .init(999_999)), whole: false)
            #expect(tools.ran == ["ps -axo pid=,ppid=,comm="])
            var left = true
            for _ in 0..<50 where left {
                let state = Tools.shell.run(["ps", "-o", "stat=", "-p", Swift.String(sleeping)]).output
                left = !state.isEmpty && !state.hasPrefix("Z")
                if left { _ = Tools.shell.run(["sleep", "0.1"]) }
            }
            #expect(!left)
        }

        @Test
        func `a list of processes whose parents go round in a circle ends`() {
            let listed = "10 12 /b/release\n11 10 /bin/a\n12 11 /bin/b\n20 20 /b/release\n21 20 /bin/c\n"
            #expect(Release.Server.Queue.beneath("10", whole: false, like: "20", in: listed) == ["11", "12"])
            #expect(Release.Server.Queue.beneath("20", whole: true, like: "10", in: listed) == ["21", "20"])
        }

        @Test
        func `a folder whose newest ticket has the largest number gives no ticket after it`() throws {
            let tools = Tools()
            let queue = Release.Server.Queue.files(tools.folder, program: tools.program())
            try tools.write("\(UInt.max)", "")
            #expect(queue.take() == nil)
        }
    }
#endif
