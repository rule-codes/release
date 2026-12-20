#if Server
    extension Release {
        public struct Server: Sendable, Equatable {
            public let product: Package.Product.Name

            public let repository: IETF.RFC.`3986`.URI

            public let image: OCI.Distribution.Reference

            public let health: IETF.RFC.`3986`.URI

            public let toolchain: Toolchain

            public let platform: OCI.Image.Platform

            public let folder: Path::Path?

            public let check: Check?

            public let own: [Package.Resolution.Reference.Identity]

            public let after: [Dependency]

            public init(
                product: Package.Product.Name,
                repository: IETF.RFC.`3986`.URI,
                image: OCI.Distribution.Reference,
                health: IETF.RFC.`3986`.URI,
                toolchain: Toolchain,
                platform: OCI.Image.Platform,
                folder: Path::Path? = nil,
                check: Check? = nil,
                own: [Package.Resolution.Reference.Identity] = [],
                after: [Dependency] = []
            ) {
                self.after = after
                self.product = product
                self.repository = repository
                self.image = image
                self.health = health
                self.toolchain = toolchain
                self.platform = platform
                self.folder = folder
                self.check = check
                self.own = own
            }
        }
    }

    extension Release.Server {
        public static let kept: Cardinal = 3

        public static let backtracer: Path::Path = "swift-backtrace-static"

        public static let resolution = "Resolve every dependency to its latest for the release"

        public static let owned = "Resolve the product's own packages to their latest for the release"

        public static let day: Swift.Duration = .seconds(24 * 60 * 60)
    }
#endif
