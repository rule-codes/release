#if Server
    extension Release.Server.Check {
        struct Names: Sendable, Equatable {
            let network: Swift.String
            let database: Swift.String
            let server: Swift.String

            init(_ name: Swift.String) {
                let base = "check-" + Swift.String(name.map { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) ? $0 : "-" })
                self.network = base
                self.database = base + "-database"
                self.server = base + "-server"
            }
        }
    }
#endif
