#if Server
    extension Release.Server {
        public struct Migration: Sendable, Hashable {
            public let name: Swift.String

            public init(_ name: some StringProtocol) {
                self.name = Swift.String(name)
            }
        }
    }

    extension Release.Server.Migration {
        package static let statement = """
            SELECT c.table_schema || '.' || c.table_name || ': ' || x.name \
            FROM information_schema.columns c, \
            LATERAL xmltable('/table/row' PASSING query_to_xml(format('SELECT "name" FROM %I.%I', c.table_schema, c.table_name), false, false, '') \
            COLUMNS name text PATH 'name') x \
            WHERE c.column_name = 'name' AND c.table_name ILIKE '%migrations%' ORDER BY 1
            """

        package static let shape = """
            SELECT table_schema || '.' || table_name || '.' || column_name || ' ' || data_type || CASE is_nullable WHEN 'NO' THEN ' not null' ELSE '' END \
            FROM information_schema.columns WHERE table_schema NOT IN ('pg_catalog', 'information_schema') \
            UNION ALL SELECT schemaname || '.' || indexname || ' index' FROM pg_indexes WHERE schemaname NOT IN ('pg_catalog', 'information_schema') ORDER BY 1
            """

        static func unrecorded(from before: [Swift.String], to after: [Swift.String]) -> [Self] {
            let (old, new) = (Swift.Set(before), Swift.Set(after))
            return after.filter { !old.contains($0) }.map { Self("unrecorded, added: \($0)") }
                + before.filter { !new.contains($0) }.map { Self("unrecorded, removed: \($0)") }
        }

        static func quoted(_ migrations: [Self]) -> Swift.String {
            migrations.map { "'" + $0.name.split(separator: "'", omittingEmptySubsequences: false).joined(separator: #"'\''"#) + "'" }.joined(separator: " ")
        }

        static func sources(running: [Self], named: [Self], file: File?) -> [Swift.String] {
            running.map { migration in
                var sources = named.contains(migration) ? ["the order"] : []
                if let file, file.migrations.contains(migration) { sources.append("\(file.path)") }
                return "migration \(migration.name): named by \(sources.joined(separator: " and "))"
            }
        }

        static func refusal(running: [Self], named: [Self], file: File?) -> Swift.String? {
            let unnamed = running.filter { !named.contains($0) && file?.migrations.contains($0) != true }
            let idle = named.filter { !running.contains($0) }
            guard !unnamed.isEmpty || !idle.isEmpty else { return nil }
            var lines: [Swift.String] = []
            if !unnamed.isEmpty {
                let missing = file.map { "neither the order nor \($0.path) names" } ?? "the order does not name"
                lines.append("\(missing) \(unnamed.count) that the release would run: \(unnamed.map(\.name).joined(separator: "; "))")
            }
            if !idle.isEmpty { lines.append("the order names \(idle.count) that the release would not run: \(idle.map(\.name).joined(separator: "; "))") }
            lines.append(running.isEmpty ? "The release runs none, so its order names none." : "To release with exactly these, end the order with: migrating \(quoted(running))")
            return lines.joined(separator: "\n")
        }
    }
#endif
