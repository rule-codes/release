#if Server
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
