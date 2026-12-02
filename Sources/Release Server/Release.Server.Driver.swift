extension Release.Server {
    /// What a release runs with on one machine: the commands it starts, the files it looks at, how it waits, where
    /// it says what it did, and the machine's own places.
    public struct Driver: Sendable {
        /// Runs a command, its arguments looked up on the path, in a directory or the current one.
        public let run: @Sendable (_ arguments: [Swift.String], _ directory: Swift.String?) -> Release.Server.Output

        /// Whether a file or folder is at a path.
        public let exists: @Sendable (_ path: Swift.String) -> Bool

        /// A text file's contents, or nil when it cannot be read.
        public let read: @Sendable (_ path: Swift.String) -> Swift.String?

        /// Waits the given number of seconds.
        public let pause: @Sendable (_ seconds: Int) async -> Void

        public let log: @Sendable (Swift.String) -> Void

        /// The home folder SwiftPM and git use; the build runs with only it and a fixed path in its environment.
        /// The deployment folder is under it.
        public let home: Swift.String

        /// The clone the release builds in; it is never a working checkout.
        public let clone: Swift.String

        /// The `swift` executable of the release's toolchain.
        public let swift: Swift.String

        public init(
            run: @escaping @Sendable (_ arguments: [Swift.String], _ directory: Swift.String?) -> Release.Server.Output,
            exists: @escaping @Sendable (_ path: Swift.String) -> Bool,
            read: @escaping @Sendable (_ path: Swift.String) -> Swift.String?,
            pause: @escaping @Sendable (_ seconds: Int) async -> Void,
            log: @escaping @Sendable (Swift.String) -> Void,
            home: Swift.String,
            clone: Swift.String,
            swift: Swift.String
        ) {
            self.run = run
            self.exists = exists
            self.read = read
            self.pause = pause
            self.log = log
            self.home = home
            self.clone = clone
            self.swift = swift
        }
    }
}
