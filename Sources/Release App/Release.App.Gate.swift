#if App
    extension Release.App {
        public struct Gate: Sendable, Hashable {
            public let name: Swift.String

            public let failure: Swift.String?

            public let warning: Swift.String?

            public init(name: Swift.String, failure: Swift.String?, warning: Swift.String? = nil) {
                self.name = name
                self.failure = failure
                self.warning = warning
            }
        }
    }

    extension Release.App.Gate {
        public static func warnings(_ gates: [Self]) -> [Swift.String] {
            gates.compactMap { gate in gate.warning.map { "warning: \(gate.name): \($0)" } }
        }

        public static func refusal(_ gates: [Self]) -> Release.App.Failure? {
            let refused = gates.compactMap { gate in gate.failure.map { "\(gate.name): \($0)" } }
            return refused.isEmpty ? nil : .init("refused:\n" + refused.joined(separator: "\n"))
        }
    }
#endif
