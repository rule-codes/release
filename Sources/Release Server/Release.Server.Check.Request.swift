#if Server
    internal import ASCII
    public import IETF_RFC_3986
    public import IETF_RFC_9110

    extension Release.Server.Check {
        public struct Request: Sendable, Equatable {
            public let method: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            public let path: Swift.String

            public let host: IETF.RFC.`3986`.URI.Host?

            public let headers: [Swift.String: Swift.String]

            public let body: Swift.String?

            public let status: IETF.RFC.`9110`.Status

            public init(
                method: Swift.String = "GET",
                // swift-linter:disable:next raw concept
                // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
                path: Swift.String,
                host: IETF.RFC.`3986`.URI.Host? = nil,
                headers: [Swift.String: Swift.String] = [:],
                body: Swift.String? = nil,
                status: IETF.RFC.`9110`.Status = .ok
            ) {
                self.method = method
                self.path = path
                self.host = host
                self.headers = headers
                self.body = body
                self.status = status
            }
        }
    }

    extension Release.Server.Check.Request {
        public static func json(
            // swift-linter:disable:next raw concept
            // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            path: Swift.String,
            host: IETF.RFC.`3986`.URI.Host? = nil,
            headers: [Swift.String: Swift.String] = [:],
            body: Swift.String,
            status: IETF.RFC.`9110`.Status = .ok
        ) -> Self {
            Self(
                method: "POST",
                path: path,
                host: host,
                headers: headers.merging(["Content-Type": "application/json"]) { given, _ in given },
                body: body,
                status: status
            )
        }

        var name: Swift.String {
            "\(method) \(path)" + (host.map { " under \(Swift.String(ascii: $0))" } ?? "")
        }

        func question(at address: Swift.String) -> Release.Server.Question {
            let port = address.split(separator: ":").last.map(Swift.String.init) ?? ""
            let authority = host.map { "\(Swift.String(ascii: $0)):\(port)" } ?? address
            return Release.Server.Question(
                method: method,
                address: "http://\(authority)\(path)",
                headers: headers,
                body: body,
                local: true
            )
        }
    }
#endif
