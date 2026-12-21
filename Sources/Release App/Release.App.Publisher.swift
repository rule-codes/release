#if App
    extension Release.App {
        public struct Publisher: Sendable {
            public let site: Path::Path

            public let forbidden: [Swift.String]

            public let build: [Swift.String]

            public let deploy: [Swift.String]

            public let acknowledge: Swift.String

            public let ready: @Sendable () -> [Gate]

            public let sale: @Sendable () -> [Gate]

            public let product: @Sendable (_ page: Swift.String, _ build: Build) -> Swift.String

            public let page: @Sendable (_ page: Swift.String) -> Swift.String

            public init(
                site: Path::Path,
                forbidden: [Swift.String],
                build: [Swift.String],
                deploy: [Swift.String],
                acknowledge: Swift.String,
                ready: @escaping @Sendable () -> [Gate] = { [] },
                sale: @escaping @Sendable () -> [Gate] = { [] },
                product: @escaping @Sendable (_ page: Swift.String, _ build: Build) -> Swift.String,
                page: @escaping @Sendable (_ page: Swift.String) -> Swift.String = { $0 }
            ) {
                self.site = site
                self.forbidden = forbidden
                self.build = build
                self.deploy = deploy
                self.acknowledge = acknowledge
                self.ready = ready
                self.sale = sale
                self.product = product
                self.page = page
            }
        }
    }

    extension Release.App.Publisher {
        public func forbidden(in bytes: [Byte]) -> [Swift.String] {
            forbidden.filter { text in
                let needle = Swift.Array(text.utf8).map(Byte.init(bitPattern:))
                guard !needle.isEmpty, bytes.count >= needle.count else { return false }
                return bytes.indices.dropLast(needle.dropFirst().count).contains { start in bytes[start..<(start + needle.count)].elementsEqual(needle) }
            }
        }
    }
#endif
