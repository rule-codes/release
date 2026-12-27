#if Server
    extension Release.Server.Check {
        struct Names: Sendable, Equatable {
            let network: Release.Server.Engine.Name
            let database: Release.Server.Engine.Name
            let server: Release.Server.Engine.Name
            let before: Release.Server.Engine.Name

            init(_ name: Swift.String) {
                self.network = .init(checking: name, .network)
                self.database = .init(checking: name, .database)
                self.server = .init(checking: name, .server)
                self.before = .init(checking: name, .before)
            }
        }
    }

    extension Release.Server.Check.Names {
        var containers: [Release.Server.Engine.Name] { [server, before, database] }
    }
#endif
