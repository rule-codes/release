#if Command
    import File_System
    import File_System_Interface
    import Kernel
    import Kernel_File

    extension Release.Server.Queue {
        static func files(_ folder: Path::Path, reading: File.System.Reading = .system, writing: File.System.Writing = .system) -> Self {
            @Sendable func numbers() -> [Cardinal] {
                let entries: [File.Directory.Entry]
                do { entries = try reading.list(at: File.Directory(folder)) } catch { return [] }
                return entries.compactMap { UInt("\($0.name)").map(Cardinal.init) }
            }
            @Sendable func file(_ number: Cardinal) -> Path::Path? { folder.appended("\(number)") }
            let process = "\(Kernel.Process.current)"
            return Self(
                take: { _ in
                    for _ in 0..<100 {
                        let ticket = (numbers().max() ?? .zero) + .one
                        guard let path = file(ticket) else { return nil }
                        do {
                            try writing.write(Swift.Array(process.utf8).map(Byte.init(bitPattern:)), to: path, intermediates: .created, options: .init(strategy: .noClobber))
                            return ticket
                        } catch {
                            continue
                        }
                    }
                    return nil
                },
                others: { input in
                    numbers().filter { $0 != input.ticket }.compactMap { other in
                        guard let path = file(other) else { return nil }
                        var holder = ""
                        do {
                            holder = Swift.String(decoding: try reading.bytes(at: path).map(\.bitPattern), as: UTF8.self)
                        } catch {}
                        let id = Int32(Release.trimmed(holder)).map { Kernel.Process.ID($0) }
                        if let id, !Kernel.Process.Kill.exists(id) {
                            do { try writing.delete(at: path, contents: .kept) } catch {}
                            return nil
                        }
                        return .init(number: other, process: id)
                    }
                },
                give: { input in
                    guard let path = file(input.ticket) else { return }
                    do { try writing.delete(at: path, contents: .kept) } catch {}
                }
            )
        }
    }
#endif
