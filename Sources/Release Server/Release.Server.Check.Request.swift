#if Server
    extension Release.Server.Check {
        public struct Request: Sendable, Equatable {
            public let method: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the path and query of a request as it is written after the address, handed to curl as written; not a folder on this machine.
            public let path: Swift.String

            public let host: Swift.String?

            public let headers: [Swift.String: Swift.String]

            public let body: Swift.String?

            // swift-linter:disable:next raw concept
            // REASON: the status as curl prints it, only ever compared with that text; the check never reads its class or meaning.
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

        var name: Swift.String {
            "\(method) \(path)" + (host.map { " under \($0)" } ?? "")
        }

        func arguments(at address: Swift.String) -> [Swift.String] {
            var arguments = ["--request", method]
            if let host { arguments += ["--header", "Host: \(host)"] }
            for (name, value) in headers.sorted(by: { $0.key < $1.key }) { arguments += ["--header", "\(name): \(value)"] }
            if let body { arguments += ["--data-binary", body] }
            return arguments + ["http://\(address)\(path)"]
        }
    }
#endif
