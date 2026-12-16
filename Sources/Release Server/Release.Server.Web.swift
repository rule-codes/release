#if Server
    public import IETF_RFC_9110
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Web: Web.Interface, Sendable {
            public protocol Interface {
                func ask(_ question: Release.Server.Question) async -> Release.Server.Answer
            }
        }
    }

    extension Release.Server {
        public struct Question: Sendable, Equatable {
            public let method: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the whole address of the request as it is written, scheme and authority included.
            public let address: Swift.String

            public let headers: [Swift.String: Swift.String]

            public let body: Swift.String?

            public let local: Swift.Bool

            public let timeout: Swift.Duration

            public init(
                method: Swift.String = "GET",
                // swift-linter:disable:next raw concept
                // REASON: the whole address of the request as it is written, scheme and authority included.
                address: Swift.String,
                headers: [Swift.String: Swift.String] = [:],
                body: Swift.String? = nil,
                local: Swift.Bool = false,
                timeout: Swift.Duration = .seconds(30)
            ) {
                self.method = method
                self.address = address
                self.headers = headers
                self.body = body
                self.local = local
                self.timeout = timeout
            }
        }

        public struct Answer: Sendable, Equatable {
            public let status: IETF.RFC.`9110`.Status?
            public let body: Swift.String

            public let failure: Swift.String

            public init(status: IETF.RFC.`9110`.Status?, body: Swift.String = "", failure: Swift.String = "") {
                self.status = status
                self.body = body
                self.failure = failure
            }

            public var code: Swift.String {
                status.map { "\($0.code)" } ?? "000"
            }
        }
    }
#endif
