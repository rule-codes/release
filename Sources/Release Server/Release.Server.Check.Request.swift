#if Server
    extension Release.Server.Check {
        /// One request a server's image must answer before it is pushed, with the status it must answer with.
        public struct Request: Sendable, Equatable {
            /// The request's method, such as `GET` or `POST`.
            public let method: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            /// The path the request asks, with its query, starting with `/`.
            public let path: Swift.String

            /// The `Host` the request is asked under, for a server that serves more than one; nil asks under the
            /// address the image answers at.
            public let host: Swift.String?

            /// The request's other headers, by name.
            public let headers: [Swift.String: Swift.String]

            /// What the request posts, or nil when it posts nothing.
            public let body: Swift.String?

            // swift-linter:disable:next raw concept
            // REASON: the status as curl prints it, only ever compared with that text; the check never reads its class or meaning.
            /// The status the server must answer with.
            public let status: Int

            public init(
                method: Swift.String = "GET",
                // swift-linter:disable:next raw concept
                // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
                path: Swift.String,
                host: Swift.String? = nil,
                headers: [Swift.String: Swift.String] = [:],
                body: Swift.String? = nil,
                // swift-linter:disable:next raw concept
                // REASON: the status as curl prints it, only ever compared with that text; the check never reads its class or meaning.
                status: Int = 200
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
        /// A JSON post, such as a JSON-RPC call: the body goes as `application/json`.
        public static func json(
            // swift-linter:disable:next raw concept
            // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            path: Swift.String,
            host: Swift.String? = nil,
            headers: [Swift.String: Swift.String] = [:],
            body: Swift.String,
            // swift-linter:disable:next raw concept
            // REASON: the status as curl prints it, only ever compared with that text; the check never reads its class or meaning.
            status: Int = 200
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

        /// The request in a line of a report, such as `GET /health` or `GET / under example.com`.
        var name: Swift.String {
            "\(method) \(path)" + (host.map { " under \($0)" } ?? "")
        }

        /// What curl is asked, after its own options, to make the request at an address such as `127.0.0.1:32768`.
        func arguments(at address: Swift.String) -> [Swift.String] {
            var arguments = ["--request", method]
            if let host { arguments += ["--header", "Host: \(host)"] }
            for (name, value) in headers.sorted(by: { $0.key < $1.key }) { arguments += ["--header", "\(name): \(value)"] }
            if let body { arguments += ["--data-binary", body] }
            return arguments + ["http://\(address)\(path)"]
        }
    }
#endif
