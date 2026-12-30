#if Server
    internal import ASCII_Grammar

    extension Release.Server.Database {
        public struct Address: Sendable {
            package let settings: [Swift.String: Swift.String]

            package let host: IETF.RFC.`3986`.URI.Host

            package let mode: Swift.String

            public init(_ text: Swift.String) throws(Release.Server.Cause) {
                let uri: IETF.RFC.`3986`.URI
                do throws(IETF.RFC.`3986`.Error) { uri = try IETF.RFC.`3986`.URI(text) } catch { throw Self.unreadable }
                guard uri.scheme.map({ ["postgres", "postgresql"].contains("\($0)") }) == true, let host = uri.host, let user = uri.userinfo?.user, !user.isEmpty else {
                    throw Self.unreadable
                }
                self.host = host
                mode = uri.query?.first(for: "sslmode") ?? "require"
                var settings = [
                    "PGHOST": Swift.String(ascii: host).filter { !"[]".contains($0) },
                    "PGPORT": "\(uri.port?.value ?? 5432)",
                    "PGUSER": try Self.plain(user),
                    "PGSSLMODE": mode,
                ]
                if let password = uri.userinfo?.password { settings["PGPASSWORD"] = try Self.plain(password) }
                if let database = uri.path.first(where: { !$0.isEmpty }) { settings["PGDATABASE"] = try Self.plain(database) }
                self.settings = settings
            }
        }
    }

    extension Release.Server.Database.Address {
        static let unreadable = Release.Server.Cause("what was given as the database's address is no address of a PostgreSQL database; it is not shown")

        private static func plain(_ text: Swift.String) throws(Release.Server.Cause) -> Swift.String {
            guard let decoded = IETF.RFC.`3986`.percentDecodedText(text) else { throw unreadable }
            return decoded
        }

        package func withheld(from text: Swift.String) -> Swift.String {
            let parts = ["PGHOST", "PGUSER", "PGPASSWORD", "PGDATABASE"].compactMap { settings[$0] }.filter { !$0.isEmpty }
            let lines = text.split(separator: "\n").map { Swift.String($0) }
            return parts.reduce(lines) { lines, part in
                lines.map { $0.contains(part) ? "(a line that names the database's address is not shown)" : $0 }
            }
            .joined(separator: "\n")
        }
    }

    extension Release.Server.Database.Address: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
        public var description: Swift.String { "(a database's address, not shown)" }

        public var debugDescription: Swift.String { description }

        public var customMirror: Mirror { Mirror(self, children: []) }
    }

    extension Release.Server.Database.Address: Swift.Equatable {}
    extension Release.Server.Database.Address: Swift.Hashable {}
#endif
