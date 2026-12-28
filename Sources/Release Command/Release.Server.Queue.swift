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
            @Sendable func tickets() -> [(number: Cardinal, phase: Release.Server.Ticket.Phase)] {
                let entries: [File.Directory.Entry]
                do { entries = try reading.list(at: File.Directory(folder)) } catch { return [] }
                return entries.compactMap { named("\($0.name)") }
            }
            @Sendable func file(_ number: Cardinal, _ phase: Release.Server.Ticket.Phase) -> Path::Path? {
                folder.appended(phase == .building ? "\(number)" : "\(number).\(phase.rawValue)")
            }
            let process = "\(Kernel.Process.current)"
            return Self(
                take: { _ in
                    for _ in 0..<100 {
                        let ticket: Cardinal
                        do throws(Cardinal.Error) {
                            ticket = try (tickets().lazy.map(\.number).max() ?? .zero).add.exact(.one)
                        } catch {
                            return nil
                        }
                        guard let path = file(ticket, .building) else { return nil }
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
                        guard let path = file(other.number, other.phase) else { return nil }
                        var holder = ""
                        do {
                            holder = Swift.String(decoding: try reading.bytes(at: path).map(\.bitPattern), as: UTF8.self)
                        } catch {}
                        let id = Int32(Swift.String(holder.trimming(where: \.isWhitespace))).map { Kernel.Process.ID($0) }
                        if let id, !Kernel.Process.Kill.exists(id) {
                            do { try writing.delete(at: path, contents: .kept) } catch {}
                            return nil
                        }
                        return .init(number: other.number, process: id, phase: other.phase)
                    }
                },
                move: { input in
                    guard let from = file(input.ticket, input.phase), let to = file(input.ticket, input.next) else { return false }
                    do {
                        try writing.move(from: from, to: to, options: .init())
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
                        guard let path = file(input.ticket, phase) else { continue }
                        do { try writing.delete(at: path, contents: .kept) } catch {}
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
            let rows = listed.split(separator: "\n").map { $0.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(Swift.String.init) }.filter { $0.count == 3 }
            func program(_ id: Swift.String) -> Substring? { rows.first { $0[0] == id }?[2].split(separator: "/").last }
            guard let runs = program(process), runs == program(own) else { return [] }
            let beneath = Swift.Dictionary(grouping: rows, by: { $0[1] })
            var found: [Swift.String] = []
            var next = [process]
            while let parent = next.popLast() {
                let children = (beneath[parent] ?? []).map { $0[0] }.filter { $0 != process && !found.contains($0) }
                found += children
                next += children
            }
            return whole ? found + [process] : found
        }
    }
#endif
