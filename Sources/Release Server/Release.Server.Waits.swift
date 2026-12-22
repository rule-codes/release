#if Server
    extension Release.Server {
        public enum Waits {}
    }

    extension Release.Server.Waits {
        public static let turn: Swift.Duration = .seconds(1)

        public static let polite: Cardinal = 10

        public static let ending: Cardinal = 30

        public static let interval: Swift.Duration = .seconds(3)

        public static let start: Cardinal = 40

        public static let deployment: Cardinal = 200

        public static let health: Cardinal = 20

        public static let answers: Cardinal = 5

        public static let pushes: Cardinal = 3

        public static let records: Cardinal = 3
    }
#endif
