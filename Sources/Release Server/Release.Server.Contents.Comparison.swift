#if Server
    extension Release.Server.Contents {
        public struct Comparison: Sendable, Hashable {
            public let lines: [Swift.String]

            public let differences: Cardinal

            public init(source: Release.Server.Contents, target: Release.Server.Contents) {
                var rows = [["", "source", "target", ""]]
                var differing: [Swift.String] = []
                for kind in Kind.allCases {
                    let old = source.values(of: kind)
                    let new = target.values(of: kind)
                    let names = Swift.Set(old.keys).union(new.keys).sorted()
                    let unlike = names.filter { old[$0] != new[$0] }
                    if kind.single {
                        for name in names { rows.append(["\(kind.rawValue) \(name)", old[name] ?? "none", new[name] ?? "none", old[name] == new[name] ? "same" : "DIFFERS"]) }
                    } else {
                        rows.append([kind.plural, "\(old.count)", "\(new.count)", unlike.isEmpty ? "same" : "\(unlike.count) DIFFER"])
                    }
                    for name in unlike { differing.append("differs: \(kind.rawValue) \(name)\n  source: \(old[name] ?? "none")\n  target: \(new[name] ?? "none")") }
                }
                lines = Self.aligned(rows) + differing
                differences = Cardinal(UInt(differing.count))
            }
        }
    }

    extension Release.Server.Contents {
        func values(of kind: Kind) -> [Swift.String: Swift.String] {
            Dictionary(entries.lazy.filter { $0.kind == kind }.map { ($0.name, $0.value) }) { first, second in first + "\n" + second }
        }
    }

    extension Release.Server.Contents.Comparison {
        private static func aligned(_ rows: [[Swift.String]]) -> [Swift.String] {
            var widths: [Swift.Int] = []
            for row in rows {
                for (column, cell) in row.enumerated() {
                    if column == widths.count { widths.append(0) }
                    widths[column] = max(widths[column], cell.count)
                }
            }
            return rows.map { row in
                let cells = zip(row, widths).map { cell, width in cell + Swift.String(repeating: " ", count: width - cell.count) }
                return Swift.String(cells.joined(separator: "  ").reversed().drop { $0 == " " }.reversed())
            }
        }
    }
#endif
