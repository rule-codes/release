#if Command
    import File_System
    import File_System_Interface
    import ISO_9945_Kernel_Process
    import Kernel
    import Kernel_File

    extension Release.Server.Queue {
        static func files(
            _ folder: Path::Path,
            program: Process.Program,
            reading: File.System.Reading = .system,
            writing: File.System.Writing = .system
        ) -> Self {
            @Sendable func tickets() -> [(number: Cardinal, phase: Release.Server.Ticket.Phase, path: Path::Path)] {
                let entries: [File.Directory.Entry]
                do { entries = try reading.list(at: File.Directory(folder)) } catch { return [] }
                return entries.compactMap { entry in
                    guard let path = entry.validPath, let ticket = named("\(entry.name)") else { return nil }
                    return (ticket.number, ticket.phase, path)
                }
            }
            @Sendable func file(_ number: Cardinal, _ phase: Release.Server.Ticket.Phase) throws(Path::Path.Component.Error) -> Path::Path {
                try folder.appending(phase == .building ? "\(number)" : "\(number).\(phase.rawValue)")
            }
            let process = "\(Kernel.Process.current)"
            return Self(
                take: { _ in
                    for _ in 0..<100 {
                        let ticket: Cardinal
                        let path: Path::Path
                        do {
                            ticket = try (tickets().lazy.map(\.number).max() ?? .zero).add.exact(.one)
                            path = try file(ticket, .building)
                        } catch {
                            return nil
                        }
                        do {
                            try writing.write(process.utf8.map(Byte.init(bitPattern:)), to: path, intermediates: .created, options: .init(strategy: .noClobber))
                            return ticket
                        } catch {
                            continue
                        }
                    }
                    return nil
                },
                others: { input in
                    tickets().filter { $0.number != input.ticket }.compactMap { other in
                        var holder = ""
                        do {
                            holder = Swift.String(decoding: try reading.bytes(at: other.path).map(\.bitPattern), as: UTF8.self)
                        } catch {}
                        let id = Int32(Swift.String(holder.trimming(where: \.isWhitespace))).map { Kernel.Process.ID($0) }
                        if let id, !Kernel.Process.Kill.exists(id) {
                            do { try writing.delete(at: other.path, contents: .kept) } catch {}
                            return nil
                        }
                        return .init(number: other.number, process: id, phase: other.phase)
                    }
                },
                move: { input in
                    do {
                        try writing.move(from: try file(input.ticket, input.phase), to: try file(input.ticket, input.next), options: .init())
                        return true
                    } catch {
                        return false
                    }
                },
                end: { input in
                    guard let process = input.ticket.process else { return }
                    let listed = program.run(["ps", "-axo", "pid=,ppid=,comm="]).output
                    let own = "\(Kernel.Process.current)"
                    for id in Self.beneath("\(process)", whole: input.whole, like: own, in: listed) {
                        guard let number = Int32(id) else { continue }
                        do { try Kernel.Process.Kill.kill(.init(number), .terminate) } catch {}
                    }
                },
                stopped: { input in tickets().contains { $0.number == input.ticket && $0.phase == .stopped } },
                give: { input in
                    for phase in Release.Server.Ticket.Phase.allCases {
                        do { try writing.delete(at: try file(input.ticket, phase), contents: .kept) } catch {}
                    }
                }
            )
        }

        package static func named(_ name: Swift.String) -> (number: Cardinal, phase: Release.Server.Ticket.Phase)? {
            let parts = name.split(separator: ".", maxSplits: 1)
            guard let number = parts.first.flatMap({ UInt($0) }) else { return nil }
            guard parts.count == 2 else { return (Cardinal(number), .building) }
            return Release.Server.Ticket.Phase(rawValue: Swift.String(parts[1])).map { (Cardinal(number), $0) }
        }

        package static func beneath(_ process: Swift.String, whole: Swift.Bool, like own: Swift.String, in listed: Swift.String) -> [Swift.String] {
            let rows = listed.split(separator: "\n").compactMap { line -> (id: Swift.String, parent: Swift.String, program: Substring)? in
                let fields = line.split(separator: " ", maxSplits: 2)
                guard fields.count == 3, let id = fields.first, let parent = fields.dropFirst().first, let program = fields.last else { return nil }
                return (Swift.String(id), Swift.String(parent), program)
            }
            func program(_ id: Swift.String) -> Substring? { rows.first { $0.id == id }?.program.split(separator: "/").last }
            guard let runs = program(process), runs == program(own) else { return [] }
            let beneath = Swift.Dictionary(grouping: rows, by: \.parent)
            var found: [Swift.String] = []
            var next = [process]
            while let parent = next.popLast() {
                let children = (beneath[parent] ?? []).map(\.id).filter { $0 != process && !found.contains($0) }
                found += children
                next += children
            }
            return whole ? found + [process] : found
        }
    }
#endif
