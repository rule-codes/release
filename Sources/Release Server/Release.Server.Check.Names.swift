#if Server
    extension Release.Server.Check {
        struct Names: Sendable, Equatable {
            let network: Release.Server.Engine.Name
            let database: Release.Server.Engine.Name
            let server: Release.Server.Engine.Name
            let before: Release.Server.Engine.Name

            init(_ name: Swift.String) throws(Release.Server.Engine.Name.Error) {
                let base = "check-" + Swift.String(name.map { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) ? $0 : "-" })
                self.network = try .init(base)
                self.database = try .init(base + "-database")
                self.server = try .init(base + "-server")
                self.before = try .init(base + "-before")
            }
        }
    }

    extension Release.Server.Check.Names {
        var containers: [Release.Server.Engine.Name] { [server, before, database] }
    }
#endif
