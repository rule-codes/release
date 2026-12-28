#if Command
    import ASCII_Grammar
    import IETF_RFC_3986
    import Path
    import Process
    import Process_Interface
    package import Release_Server

    extension Release.Server {
        package struct Local: Sendable {
            let address: Database.Address

            private let authority: Swift.String

            package init(_ text: Swift.String) throws(Cause) {
                let uri = try Cause.unshown { () throws(IETF.RFC.`3986`.Error) in try IETF.RFC.`3986`.URI(text) }
                guard let user = uri.userinfo else { throw .unshown }
                self.address = try Database.Address(text)
                self.authority = "\(user)@\(address.host.isLoopback ? Self.inside : Swift.String(ascii: address.host)):\(uri.port?.value ?? 5432)"
            }
        }
    }

    extension Release.Server.Local {
        static let variable = "RELEASE_POSTGRES_URI"

        static let inside = "host.docker.internal"

        static func named(_ given: Swift.String?, user: Swift.String?) throws(Release.Server.Cause) -> Self {
            if let given, !given.isEmpty { return try Self(given) }
            return try Self("postgres://\(user ?? "postgres")@127.0.0.1:5432/postgres?sslmode=disable")
        }

        func scratch(_ name: ISO.`9075`.`2`.Identifier) throws(Release.Server.Cause) -> Release.Server.Scratch {
            let text = "postgres://\(authority)/\(name.name)?sslmode=\(address.mode)"
            return .init(name: name, address: try Release.Server.Cause.unshown { () throws(IETF.RFC.`3986`.Error) in try IETF.RFC.`3986`.URI(text) })
        }
    }

    extension Release.Server.Cause {
        static let unshown = Self("the address of the local PostgreSQL is no address; it is not shown")

        static func unshown<Value, Failure: Swift.Error>(_ make: () throws(Failure) -> Value) throws(Self) -> Value {
            do throws(Failure) { return try make() } catch { throw .unshown }
        }
    }
#endif
