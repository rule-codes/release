#if App
    import TOML

    extension Release.App {
        public struct Claims: Sendable, Hashable {
            public let list: [Claim]

            public init(list: [Claim]) {
                self.list = list
            }
        }
    }

    extension Release.App.Claims {
        public init(toml: Swift.String) throws(Unreadable) {
            let document: TOML.Table
            do throws(TOML.Parse.Error) {
                document = try TOML.Parse.table(toml)
            } catch {
                throw .init("claims.toml \(error)")
            }
            guard let claims = document["claim"]?.array, !claims.isEmpty else { throw .init("claims.toml states no claims") }
            guard document.keys == ["claim"] else { throw .init("claims.toml states more than claims") }
            var list: [Claim] = []
            list.reserveCapacity(claims.count)
            for (index, value) in claims.enumerated() {
                guard let table = value.table else { throw .init("claim \(index + 1) is not a table") }
                guard let id = Self.string(table["id"]) else { throw .init("claim \(index + 1) has no id") }
                guard !list.contains(where: { $0.id == id }) else { throw .init("\(id) is claimed twice") }
                guard let says = Self.string(table["says"]) else { throw .init("\(id) has no wording") }
                let names = table["tests"]?.array ?? []
                let tests = names.compactMap(\.string)
                guard !tests.isEmpty, tests.count == names.count else { throw .init("\(id) names no test, or one that is not a string") }
                let limit = Self.string(table["limit"])
                guard limit != nil || table["limit"] == nil else { throw .init("\(id) has a limit without wording") }
                if let other = table.keys.first(where: { !["id", "says", "tests", "limit"].contains($0) }) {
                    throw .init("\(id) has a key that a claim does not know: \(other)")
                }
                list.append(.init(id: id, says: says, tests: tests, limit: limit))
            }
            self.init(list: list)
        }

        private static func string(_ value: TOML.Value?) -> Swift.String? {
            value?.string.flatMap { $0.isEmpty ? nil : $0 }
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
