#if Command
    import File_System
    import File_System_Interface
    import Kernel

    extension Release.Server.Queue {
        // swift-linter:disable:next raw concept
        // REASON: a folder on this machine beside the release clone, validated as a path on each call.
        static func files(_ folder: Swift.String, reading: File.System.Reading = .system, writing: File.System.Writing = .system) -> Self {
            @Sendable func numbers() -> [Int] {
                guard let directory = try? File.Directory(validating: folder), let entries = try? reading.list(at: directory) else { return [] }
                return entries.compactMap { Int("\($0.name)") }
            }
            @Sendable func file(_ number: Int) -> File.Path? { try? File.Path(validating: "\(folder)/\(number)") }
            let process = "\(Kernel.Process.current)"
            return Self(
                take: { _ in
                    for _ in 0..<100 {
                        let ticket = (numbers().max() ?? 0) + 1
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
                        let holder = (try? reading.bytes(at: path)).map { Swift.String(decoding: $0.map(\.bitPattern), as: UTF8.self) } ?? ""
                        let id = Int32(Release.Server.Check.trimmed(holder)).map { Kernel.Process.ID($0) }
                        if let id, !Kernel.Process.Kill.exists(id) {
                            try? writing.delete(at: path, contents: .kept)
                            return nil
                        }
                        return .init(number: other, process: Release.Server.Check.trimmed(holder))
                    }
                },
                give: { input in
                    guard let path = file(input.ticket) else { return }
                    try? writing.delete(at: path, contents: .kept)
                }
            )
        }
    }
#endif
