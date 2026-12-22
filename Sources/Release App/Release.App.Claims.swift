#if App
    extension Release.App {
        public struct Claims: Sendable, Equatable {
            public let list: [Claim]

            public init(list: [Claim]) {
                self.list = list
            }
        }
    }

    extension Release.App.Claims {
        public init(toml: Swift.String) throws(Unreadable) {
            var tables: [Table] = []
            var table: Table?
            var list: [Swift.String]?
            for (index, raw) in toml.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let line = Swift.String(raw.trimming(where: \.isWhitespace))
                let refused = Unreadable("claims.toml line \(index + 1) is not understood: \(line)")
                if line.isEmpty || line.hasPrefix("#") { continue }
                if var open = list {
                    if line == "]" {
                        table?.tests = open
                        list = nil
                    } else if let string = Self.string(line.hasSuffix(",") ? Swift.String(line.dropLast()) : line) {
                        open.append(string)
                        list = open
                    } else {
                        throw refused
                    }
                    continue
                }
                if line == "[[claim]]" {
                    if let table { tables.append(table) }
                    table = Table()
                    continue
                }
                guard table != nil, let equals = line.firstIndex(of: "=") else { throw refused }
                let key = Swift.String(line[..<equals].trimming(where: \.isWhitespace))
                let value = Swift.String(line[line.index(after: equals)...].trimming(where: \.isWhitespace))
                switch key {
                case "id":
                    guard let string = Self.string(value), table?.id == nil else { throw refused }
                    table?.id = string

                case "says":
                    guard let string = Self.string(value), table?.says == nil else { throw refused }
                    table?.says = string

                case "limit":
                    guard let string = Self.string(value), !string.isEmpty, table?.limit == nil else { throw refused }
                    table?.limit = string

                case "tests":
                    guard table?.tests == nil else { throw refused }
                    if value == "[" {
                        list = []
                    } else if value.hasPrefix("["), value.hasSuffix("]"), let string = Self.string(Swift.String(value.dropFirst().dropLast())) {
                        table?.tests = [string]
                    } else {
                        throw refused
                    }

                default:
                    throw refused
                }
            }
            if let table { tables.append(table) }
            guard list == nil else { throw .init("claims.toml ends inside a list") }
            guard !tables.isEmpty else { throw .init("claims.toml states no claims") }
            var claims: [Claim] = []
            claims.reserveCapacity(tables.count)
            for (index, table) in tables.enumerated() {
                guard let id = table.id, !id.isEmpty else { throw .init("claim \(index + 1) has no id") }
                guard !claims.contains(where: { $0.id == id }) else { throw .init("\(id) is claimed twice") }
                guard let says = table.says, !says.isEmpty else { throw .init("\(id) has no wording") }
                guard let tests = table.tests, !tests.isEmpty else { throw .init("\(id) names no test") }
                claims.append(.init(id: id, says: says, tests: tests, limit: table.limit))
            }
            self.init(list: claims)
        }

        static func string(_ text: Swift.String) -> Swift.String? {
            guard text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") else { return nil }
            let inner = text.dropFirst().dropLast()
            return inner.contains("\"") || inner.contains("\\") ? nil : Swift.String(inner)
        }

        public func failures(events: Swift.String) -> [Swift.String] {
            let run = Run(events: events)
            return list.flatMap { claim in
                claim.tests.compactMap { test -> Swift.String? in
                    run.failure(test).map { "\(claim.id): \(test): \($0)" }
                }
            }
        }
    }
#endif
