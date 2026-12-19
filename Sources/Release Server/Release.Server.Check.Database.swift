#if Server
    internal import ASCII
    internal import Byte
    internal import HTTP
    internal import HTTP_Server
    internal import HTTP_Server_Test_Support

    extension Release.Server.Check {
        public struct Database: Sendable, Equatable {
            public let name: ISO.`9075`.Identifier

            public let variable: Environment.Name

            public init(name: ISO.`9075`.Identifier, variable: Environment.Name) {
                self.name = name
                self.variable = variable
            }
        }
    }
#endif
