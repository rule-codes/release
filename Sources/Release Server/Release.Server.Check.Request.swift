#if Server
    internal import ASCII
    internal import IANA_Media_Types

    extension Release.Server.Check {
        public struct Request: Sendable, Equatable {
            public let method: IETF.RFC.`9110`.Method

            public let path: IETF.RFC.`3986`.URI.Path

            public let query: IETF.RFC.`3986`.URI.Query?

            public let host: IETF.RFC.`3986`.URI.Host?

            public let headers: [IETF.RFC.`9110`.Field]

            public let body: Swift.String?

            public let status: IETF.RFC.`9110`.Status

            public init(
                method: IETF.RFC.`9110`.Method = .get,
                path: IETF.RFC.`3986`.URI.Path,
                query: IETF.RFC.`3986`.URI.Query? = nil,
                host: IETF.RFC.`3986`.URI.Host? = nil,
                headers: [IETF.RFC.`9110`.Field] = [],
                body: Swift.String? = nil,
                status: IETF.RFC.`9110`.Status = .ok
            ) {
                self.method = method
                self.path = path
                self.query = query
                self.host = host
                self.headers = headers
                self.body = body
                self.status = status
            }
        }
    }

    extension Release.Server.Check.Request {
        public static func json(
            path: IETF.RFC.`3986`.URI.Path,
            query: IETF.RFC.`3986`.URI.Query? = nil,
            host: IETF.RFC.`3986`.URI.Host? = nil,
            headers: [IETF.RFC.`9110`.Field] = [],
            body: Swift.String,
            status: IETF.RFC.`9110`.Status = .ok
        ) throws(IETF.RFC.`9110`.Field.Error) -> Self {
            let type = try IETF.RFC.`9110`.Field(contentType: .json)
            return Self(
                method: .post,
                path: path,
                query: query,
                host: host,
                headers: headers.contains { $0.name == type.name } ? headers : headers + [type],
                body: body,
                status: status
            )
        }

        var target: Swift.String {
            "\(path)" + (query.map { "?\($0)" } ?? "")
        }

        var name: Swift.String {
            "\(method) \(target)" + (host.map { " under \(Swift.String(ascii: $0))" } ?? "")
        }

        func question(at address: IETF.RFC.`3986`.URI.Authority) throws(IETF.RFC.`3986`.Error) -> Release.Server.Question {
            try question(scheme: "http", host: address.host, port: address.port, route: .loopback)
        }

        func question(under origin: IETF.RFC.`3986`.URI) throws(IETF.RFC.`3986`.Error) -> Release.Server.Question {
            try question(scheme: origin.scheme.map { "\($0)" } ?? "https", host: origin.host, port: origin.port, route: .network)
        }

        private func question(
            scheme: Swift.String,
            host given: IETF.RFC.`3986`.URI.Host?,
            port: IETF.RFC.`3986`.URI.Port?,
            route: Release.Server.Question.Route
        ) throws(IETF.RFC.`3986`.Error) -> Release.Server.Question {
            let authority = (host ?? given).map { Swift.String(ascii: $0) } ?? ""
            return Release.Server.Question(
                method: method,
                address: try IETF.RFC.`3986`.URI("\(scheme)://\(authority)\(port.map { ":\($0)" } ?? "")\(target)"),
                headers: headers,
                body: body,
                route: route
            )
        }
    }
#endif
