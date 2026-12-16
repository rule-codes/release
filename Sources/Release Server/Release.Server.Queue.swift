#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Queue: Queue.Interface, Sendable {
            public protocol Interface {
                func take() -> Int?

                func others(than ticket: Int) -> [Release.Server.Ticket]

                func give(back ticket: Int)
            }
        }
    }

    extension Release.Server {
        public struct Ticket: Sendable, Equatable {
            public let number: Int
            public let process: Swift.String

            public init(number: Int, process: Swift.String) {
                self.number = number
                self.process = process
            }
        }
    }
#endif
