#if Server
    public import Kernel

    extension Release.Server {
        public struct Ticket: Sendable, Equatable {
            public let number: Cardinal
            public let process: Kernel.Process.ID?

            public init(number: Cardinal, process: Kernel.Process.ID?) {
                self.number = number
                self.process = process
            }
        }
    }
#endif
