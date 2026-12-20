#if Server
    extension Release.Server.Check {
        public struct Write: Sendable, Equatable {
            public let database: ISO.`9075`.Identifier?

            public let sizing: Swift.String

            public let statement: Swift.String

            public let limit: Swift.Duration

            public init(database: ISO.`9075`.Identifier? = nil, sizing: Swift.String, statement: Swift.String, limit: Swift.Duration) {
                self.database = database
                self.sizing = sizing
                self.statement = statement
                self.limit = limit
            }
        }
    }

    extension Release.Server.Check.Write {
        static func psql(_ sql: Swift.String, in database: ISO.`9075`.Identifier) -> [Swift.String] {
            ["psql", "--host", "127.0.0.1", "--username", "postgres", "--dbname", database.name, "--set", "ON_ERROR_STOP=1", "--command", sql]
        }

        func wrong(in container: Release.Server.Engine.Name, default name: ISO.`9075`.Identifier, _ machine: Release.Server.Machine) -> Swift.String? {
            let database = database ?? name
            do throws(Release.Server.Cause) {
                try machine.engine.execute(Self.psql(sizing, in: database), in: container)
            } catch {
                return "the database \(database.name) was not brought to production size:\n\(error.text)"
            }
            let began = machine.elapsed()
            do throws(Release.Server.Cause) {
                try machine.engine.execute(Self.psql(statement, in: database), in: container)
            } catch {
                return "the write at production size failed:\n\(error.text)"
            }
            let took = machine.elapsed() - began
            guard took <= limit else {
                return "the write at production size took \(took), over its limit of \(limit)"
            }
            machine.log("check: the write at production size took \(took) of \(limit)")
            return nil
        }
    }
#endif
