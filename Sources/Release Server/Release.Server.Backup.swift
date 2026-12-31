#if Server
    public import Time

    extension Release.Server {
        public struct Backup: Sendable, Hashable {
            public let file: Path::Path

            public let made: Time.Instant

            public init(file: Path::Path, made: Time.Instant) {
                self.file = file
                self.made = made
            }
        }
    }

    extension Release.Server.Backup {
        public static let life: Swift.Duration = .seconds(90 * 60)

        public static let kept: Cardinal = 7

        public static let held: Swift.Duration = .seconds(30 * 86_400)
    }
#endif
