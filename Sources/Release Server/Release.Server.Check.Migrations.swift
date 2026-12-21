#if Server
    extension Release.Server.Check {
        public enum Migrations: Sendable, Equatable {
            case added([Swift.String])

            case unknown(Swift.String)
        }
    }

    extension Release.Server.Check.Migrations {
        static let statement = """
            SELECT c.table_schema || '.' || c.table_name || ': ' || x.name \
            FROM information_schema.columns c, \
            LATERAL xmltable('/table/row' PASSING query_to_xml(format('SELECT "name" FROM %I.%I', c.table_schema, c.table_name), false, false, '') \
            COLUMNS name text PATH 'name') x \
            WHERE c.column_name = 'name' AND c.table_name ILIKE '%migrations%' ORDER BY 1
            """

        static func between(_ before: [Swift.String], _ after: [Swift.String]) -> Self {
            guard !after.isEmpty else { return .unknown("the new image's database names no migration") }
            let known = Swift.Set(before)
            return .added(after.filter { !known.contains($0) })
        }

        var said: Swift.String {
            switch self {
            case .added(let names) where names.isEmpty: "migrations: none that the running server has not run"

            case .added(let names):
                "WARNING, migrations: this commit runs \(names.count) that the running server has not: \(names.joined(separator: "; ")). "
                    + "Going back to the image before it does not undo them"

            case .unknown(let why):
                "WARNING, migrations: it is not known whether this commit holds one that the running server has not run. "
                    + "Going back to the image before it does not undo a migration. Why it is not known: \(why)"
            }
        }
    }
#endif
