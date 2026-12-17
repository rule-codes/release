#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Queue: Queue.Interface, Sendable {
            public protocol Interface {
                func take() -> Cardinal?

                func others(than ticket: Cardinal) -> [Release.Server.Ticket]

                func give(back ticket: Cardinal)
            }
        }
    }
#endif
