#if App
    import Product_Macro
    extension Release.App {
        @Memberwise
        public struct Publisher: Sendable {
            public let site: Path::Path

            public let forbidden: [Swift.String]

            public let build: [Swift.String]

            public let deploy: [Swift.String]

            public let acknowledge: Swift.String

            @Default({ () -> [Gate] in [] }) public let ready: @Sendable () -> [Gate]

            @Default({ () -> [Gate] in [] }) public let sale: @Sendable () -> [Gate]

            public let product: @Sendable (_ page: Swift.String, _ build: Build) -> Swift.String

            @Default({ (page: Swift.String) -> Swift.String in page }) public let page: @Sendable (_ page: Swift.String) -> Swift.String

            @Default({ (notices: Licensing.Acknowledgements) -> Swift.String in notices.page })
            public let notices: @Sendable (_ notices: Licensing.Acknowledgements) -> Swift.String
        }
    }

    extension Release.App.Publisher {
        public func forbidden(in bytes: [Byte]) -> [Swift.String] {
            forbidden.filter { text in
                let needle = text.utf8.map(Byte.init(bitPattern:))
                guard let first = needle.first else { return false }
                var rest = bytes[...]
                while let next = rest.popFirst() {
                    if next == first, rest.starts(with: needle.dropFirst()) { return true }
                }
                return false
            }
        }
    }
#endif
