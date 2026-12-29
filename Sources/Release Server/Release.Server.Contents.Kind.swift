#if Server
    extension Release.Server.Contents {
        public enum Kind: Swift.String, Sendable, Hashable, CaseIterable {
            case table

            case sequence

            case column

            case index

            case constraint

            case migration
        }
    }

    extension Release.Server.Contents.Kind {
        var single: Swift.Bool {
            switch self {
            case .table, .sequence: true
            case .column, .index, .constraint, .migration: false
            }
        }

        var plural: Swift.String {
            switch self {
            case .table: "tables"
            case .sequence: "sequences"
            case .column: "columns"
            case .index: "indexes"
            case .constraint: "constraints"
            case .migration: "migrations"
            }
        }
    }
#endif
