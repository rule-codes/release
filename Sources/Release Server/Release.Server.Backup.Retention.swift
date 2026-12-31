#if Server
    import Product_Macro

    extension Release.Server.Backup {
        @Memberwise
        public struct Retention: Sendable, Hashable {
            public let backup: Release.Server.Backup

            public let newest: Swift.Bool

            public let migrations: [Release.Server.Migration]?
        }
    }

    extension Release.Server.Backup.Retention {
        var line: Swift.String {
            var reasons = newest ? ["it is one of the newest \(Release.Server.Backup.kept)"] : []
            if let migrations {
                let days = Release.Server.Backup.held.components.seconds / 86_400
                reasons.append("it is held for at least \(days) days, as made before a release that ran migrations: \(migrations.map(\.name).joined(separator: "; "))")
            }
            return "kept \(backup.file): \(reasons.joined(separator: ", and "))"
        }
    }
#endif
