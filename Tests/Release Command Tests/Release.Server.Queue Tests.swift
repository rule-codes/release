#if Command
    import File_System_Interface
    import File_System
    import Kernel
    import Process
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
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

        @Test
        func `a line of the process list that is no process is passed over`() {
            let listed = "PID\n10 1 /b/release\n11 10\n12 10 /bin/a\n20 1 /b/release\n"
            #expect(Release.Server.Queue.beneath("10", whole: false, like: "20", in: listed) == ["12"])
        }

        @Test
        func `a folder that cannot be made has no tickets and gives none`() throws {
            let tools = Tools()
            try tools.write("file", "")
            let queue = Release.Server.Queue.files(try tools.path("file/releases"), program: tools.program())
            #expect(queue.others(than: 1).isEmpty)
            #expect(queue.take() == nil)
        }

        @Test
        func `the ticket of a release that is gone is removed, and one that names no process stays`() throws {
            let tools = Tools()
            let queue = Release.Server.Queue.files(try tools.path("releases"), program: tools.program())
            let own = Kernel.Process.current
            try tools.write("releases/1", "999999\n")
            try tools.write("releases/2.handing", " \(own)\n")
            try tools.write("releases/3/unreadable", "")
            try tools.write("releases/note.txt", "")
            let others = queue.others(than: 4).sorted { $0.number < $1.number }
            #expect(others == [.init(number: 2, process: own, phase: .handing), .init(number: 3, process: nil)])
            #expect(try tools.text("releases/1") == nil)
            #expect(queue.take() == 4)
            #expect(try tools.text("releases/4") == "\(own)")
        }

        @Test
        func `a program that is gone or has no number does not stop the end of the others`() {
            let tools = Tools()
            let own = "\(Kernel.Process.current)"
            tools.answer("ps", Tools.output(0, "\(own) 1 /b/release\n999999 1 /b/release\nx 999999 /bin/a\n999998 999999 /bin/b\n"))
            Release.Server.Queue.files(tools.folder, program: tools.program()).end(.init(number: 1, process: .init(999_999)), whole: true)
            #expect(tools.ran.count == 1)
        }

        @Test
        func `the ticket of a release that is gone is waited for by no one, though its file cannot be removed`() throws {
            let tools = Tools()
            let system = File.System.Writing.system
            let none = try tools.path("none")
            let writing = File.System.Writing(
                write: { input throws(File.System.Write.Atomic.Error) in try system.write(input.bytes, to: input.path, intermediates: input.intermediates, options: input.options) },
                delete: { _ throws(File.System.Delete.Error) in try system.delete(at: none, contents: .kept) },
                copy: { _ throws(File.System.Copy.Error) in },
                move: { _ throws(File.System.Move.Error) in }
            )
            try tools.write("releases/1", "999999")
            let queue = Release.Server.Queue.files(try tools.path("releases"), program: tools.program(), writing: writing)
            #expect(queue.others(than: 2).isEmpty)
            #expect(try tools.text("releases/1") == "999999")
        }

        @Test
        func `tickets are given in order, move once from a phase, stop, and are gone when given back`() throws {
            let tools = Tools()
            let queue = Release.Server.Queue.files(try tools.path("releases"), program: tools.program())
            #expect(Release.Server.Queue.Laws.order(queue))
            #expect(Release.Server.Queue.Laws.phases(queue))
            #expect(Release.Server.Queue.Laws.stopping(queue))
            #expect(Release.Server.Queue.Laws.giving(queue))
            #expect(queue.others(than: .zero).isEmpty)
        }

        @Test
        func `a queue that loses a ticket, a move or a return keeps not every law`() throws {
            let tools = Tools()
            let queue = Release.Server.Queue.files(try tools.path("releases"), program: tools.program())
            let alone = Release.Server.Queue(answering: Interface.Replaced(queue, Release.Server.Queue.Others.self) { _ in [] })
            #expect(!Release.Server.Queue.Laws.order(alone))
            let willing = Release.Server.Queue(answering: Interface.Replaced(queue, Release.Server.Queue.Move.self) { _ in true })
            #expect(!Release.Server.Queue.Laws.phases(willing))
            #expect(!Release.Server.Queue.Laws.stopping(willing))
            let kept = Release.Server.Queue(answering: Interface.Replaced(queue, Release.Server.Queue.Give.self) { _ in })
            #expect(!Release.Server.Queue.Laws.giving(kept))
        }
    }
#endif
