#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Queue: Queue.Interface, Sendable {
            public protocol Interface {
                func take() -> Cardinal?

                func others(than ticket: Cardinal) -> [Release.Server.Ticket]

                func move(_ ticket: Cardinal, from phase: Release.Server.Ticket.Phase, to next: Release.Server.Ticket.Phase) -> Swift.Bool

                func end(_ ticket: Release.Server.Ticket, whole: Swift.Bool)

                func stopped(_ ticket: Cardinal) -> Swift.Bool

                func give(back ticket: Cardinal)
            }
        }
    }
#endif
