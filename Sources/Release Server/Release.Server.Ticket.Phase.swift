#if Server
    extension Release.Server.Ticket {
        public enum Phase: Swift.String, Sendable, CaseIterable {
            case building
            case handing
            case following
            case stopped
        }
    }
#endif
