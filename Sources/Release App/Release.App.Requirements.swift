#if App
    extension Release.App {
        public struct Requirements: Sendable, Equatable {
            public let minimum: Swift.String

            public let architectures: [Swift.String]

            public init(minimum: Swift.String, architectures: [Swift.String]) {
                self.minimum = minimum
                self.architectures = architectures
            }
        }
    }

    extension Release.App.Requirements {
        public var silicon: Swift.Bool { architectures == ["arm64"] }

        public var sentence: Swift.String {
            silicon ? "macOS \(minimum) or later, on a Mac with Apple silicon." : "macOS \(minimum) or later. Tested on Apple silicon."
        }

        public var json: Swift.String {
            let listed = architectures.map { "\"\($0)\"" }.joined(separator: ",")
            return #"{"architectures":[\#(listed)],"macOS":"\#(minimum)","sentence":"\#(sentence)"}"#
        }
    }
#endif
