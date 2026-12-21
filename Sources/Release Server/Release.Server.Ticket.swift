#if Server
    public import Kernel

    extension Release.Server {
        public struct Ticket: Sendable, Equatable {
            public let number: Cardinal

            public let process: Kernel.Process.ID?

            public let phase: Phase

            public init(number: Cardinal, process: Kernel.Process.ID?, phase: Phase = .building) {
                self.number = number
                self.process = process
                self.phase = phase
            }
        }
    }
#endif
