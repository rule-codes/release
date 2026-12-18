#if App
    extension Release.App {
        public struct Store: Sendable, Equatable {
            public let platforms: [Platform]

            public init(platforms: [Platform]) {
                self.platforms = platforms
            }
        }
    }
#endif
