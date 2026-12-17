#if Server
    extension Release {
        public struct Server: Sendable, Equatable {
            public let product: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a git remote's URL, which git clones from, not a GitHub slug; any host that serves git is allowed.
            public let repository: Swift.String

            public let image: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: the address the release asks once the host runs the image, handed to the web contract as written.
            public let health: Swift.String

            public let toolchain: Toolchain

            public let platform: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a path inside a repository, written with / on every platform, not a folder on this machine.
            public let folder: Swift.String

            public let check: Check?

            public let own: [Swift.String]

            public let tests: Workflow?

            public init(
                product: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: a git remote's URL, which git clones from, not a GitHub slug; any host that serves git is allowed.
                repository: Swift.String,
                image: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: the address the release asks once the host runs the image, handed to the web contract as written.
                health: Swift.String,
                toolchain: Toolchain,
                platform: Swift.String = "linux/amd64",
                // swift-linter:disable:next raw concept
                // REASON: a path inside a repository, written with / on every platform, not a folder on this machine.
                folder: Swift.String = "",
                check: Check? = nil,
                own: [Swift.String] = [],
                tests: Workflow? = nil
            ) {
                self.product = product
                self.repository = repository
                self.image = image
                self.health = health
                self.toolchain = toolchain
                self.platform = platform
                self.folder = folder
                self.check = check
                self.own = own
                self.tests = tests
            }
        }
    }

    extension Release.Server {
        public static let kept = 3

        public static let label = "release.tree"

        public static let backtracer = "swift-backtrace-static"

        public static let resolution = "Resolve every dependency to its latest for the release"

        public static let owned = "Resolve the product's own packages to their latest for the release"

        public static let day = 24
    }
#endif
