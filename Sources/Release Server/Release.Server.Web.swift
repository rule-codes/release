#if Server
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
            public let method: IETF.RFC.`9110`.Method

            public let address: IETF.RFC.`3986`.URI

            public let headers: [IETF.RFC.`9110`.Field]

            public let body: Swift.String?

            public let route: Route

            public let timeout: Swift.Duration

            public init(
                method: IETF.RFC.`9110`.Method = .get,
                address: IETF.RFC.`3986`.URI,
                headers: [IETF.RFC.`9110`.Field] = [],
                body: Swift.String? = nil,
                route: Route = .network,
                timeout: Swift.Duration = .seconds(30)
            ) {
                self.method = method
                self.address = address
                self.headers = headers
                self.body = body
                self.route = route
                self.timeout = timeout
            }
        }
    }

    extension Release.Server {
        public struct Answer: Sendable, Equatable {
            public let status: IETF.RFC.`9110`.Status?
            public let headers: IETF.RFC.`9110`.Message.Headers

            public let body: Swift.String

            public let failure: Swift.String

            public init(status: IETF.RFC.`9110`.Status?, headers: IETF.RFC.`9110`.Message.Headers = [], body: Swift.String = "", failure: Swift.String = "") {
                self.status = status
                self.headers = headers
                self.body = body
                self.failure = failure
            }
        }
    }

    extension Release.Server.Answer {
        public var code: Swift.String {
            status.map { "\($0.code)" } ?? "000"
        }
    }
#endif
