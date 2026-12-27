#if Server
    extension Release.Server {
        public struct Scratch: Sendable, Hashable {
            public let name: ISO.`9075`.`2`.Identifier

            public let address: IETF.RFC.`3986`.URI

            public init(name: ISO.`9075`.`2`.Identifier, address: IETF.RFC.`3986`.URI) {
                self.name = name
                self.address = address
            }
        }
    }
#endif
