#if Server
    internal import ASCII
    internal import Byte
    internal import HTTP
    internal import HTTP_Server
    internal import HTTP_Server_Test_Support

    extension Release.Server.Check {

        public struct Crawl: Sendable, Equatable {
            public let start: [IETF.RFC.`3986`.URI.Path]

            public let limit: Cardinal

            public let least: Cardinal

            public let login: Request?

            public init(start: [IETF.RFC.`3986`.URI.Path] = [[]], limit: Cardinal = 200, least: Cardinal = 1, login: Request? = nil) {
                self.start = start
                self.limit = limit
                self.least = least
                self.login = login
            }
        }
    }
#endif
