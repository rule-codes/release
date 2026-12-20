#if Command
    import File_System
    import File_System_Interface
    import Kernel_File
    import Path

    extension Release.Server.Command {
        package struct Log: Sendable {
            package let file: Path::Path?

            package init(file: Path::Path?) {
                self.file = file
            }
        }
    }

    extension Release.Server.Command.Log {
        static let continued = "RELEASE_COMMAND_LOG"

        package static func file(in folder: Path::Path, clone: Path::Path, seconds: Int64, process: Swift.String) -> Path::Path? {
            try? folder.appending("\(clone)-\(seconds)-\(process).log")
        }

        static func opened(_ file: Path::Path?, continuing: Swift.Bool) -> Self {
            guard let file else { return Self(file: nil) }
            guard !continuing else { return Self(file: file) }
            do throws(File.System.Write.Atomic.Error) {
                try File.System.Writing.system.write([], to: file, intermediates: .created, options: .init())
            } catch {
                print("the release log \(file) was not made; this release logs only here: \(error)")
                return Self(file: nil)
            }
            return Self(file: file)
        }

        package func callAsFunction(_ line: Swift.String) {
            print(line)
            guard let file else { return }
            let bytes = Swift.Array((line + "\n").utf8).map(Byte.init(bitPattern:))
            do throws(File.System.Write.Append.Error) {
                try File.System.Write.Append.append(bytes.span, to: file)
            } catch {
                print("the release log \(file) was not written: \(error)")
            }
        }

        var named: Swift.String {
            file.map { "log: \($0)" } ?? "log: none was written"
        }
    }
#endif
