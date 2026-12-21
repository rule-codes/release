#if App
    extension Release.App.Feed {
        public struct Item: Sendable, Equatable {
            public let name: Swift.String

            public let version: Version.Tools

            public let build: Swift.String

            public let date: Time.Instant

            public let minimum: Swift.String

            public let notes: Swift.String?

            public let url: IETF.RFC.`3986`.URI

            public let signature: Swift.String

            public init(
                name: Swift.String,
                version: Version.Tools,
                build: Swift.String,
                date: Time.Instant,
                minimum: Swift.String,
                notes: Swift.String?,
                url: IETF.RFC.`3986`.URI,
                signature: Swift.String
            ) {
                self.name = name
                self.version = version
                self.build = build
                self.date = date
                self.minimum = minimum
                self.notes = notes
                self.url = url
                self.signature = signature
            }
        }
    }
#endif
