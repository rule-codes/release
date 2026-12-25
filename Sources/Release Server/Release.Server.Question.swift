#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Question: Sendable, Hashable {
            @Default(IETF.RFC.`9110`.Method.get) public let method: IETF.RFC.`9110`.Method

            public let address: IETF.RFC.`3986`.URI

            @Default([]) public let headers: [IETF.RFC.`9110`.Field]

            @Default(nil) public let body: Swift.String?

            @Default(Route.network) public let route: Route

            @Default(Swift.Duration.seconds(30)) public let timeout: Swift.Duration
        }
    }
#endif
