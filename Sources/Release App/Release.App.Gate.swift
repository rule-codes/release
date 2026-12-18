#if App
    extension Release.App {
        public struct Gate: Sendable, Equatable {
            public let name: Swift.String

            public let failure: Swift.String?

            public init(name: Swift.String, failure: Swift.String?) {
                self.name = name
                self.failure = failure
            }
        }
    }

    extension Release.App.Gate {
        public static func refusal(_ gates: [Self]) -> Release.App.Failure? {
            let refused = gates.compactMap { gate in gate.failure.map { "\(gate.name): \($0)" } }
            return refused.isEmpty ? nil : .init("refused:\n" + refused.joined(separator: "\n"))
        }
    }
#endif
