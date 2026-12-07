#if Server
    extension Release.Server.Check {
        /// What one check names in Docker: its network, its PostgreSQL and the server it starts.
        struct Names: Sendable, Equatable {
            let network: Swift.String
            let database: Swift.String
            let server: Swift.String

            /// Names from the product and commit of a release; Docker takes only letters, digits, `_`, `.` and `-`.
            init(_ name: Swift.String) {
                let base = "check-" + Swift.String(name.map { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) ? $0 : "-" })
                self.network = base
                self.database = base + "-database"
                self.server = base + "-server"
            }
        }
    }
#endif
