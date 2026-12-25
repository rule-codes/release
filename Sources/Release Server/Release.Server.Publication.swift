#if Server
    import Product_Macro
    extension Release.Server {
        @Memberwise
        public struct Publication: Sendable, Hashable {
            public let repository: IETF.RFC.`3986`.URI

            @Default("main") public let branch: Git.Branch

            public let files: [File]

            public let subject: [Swift.String]

            public let token: Keychain.Item
        }
    }
#endif
