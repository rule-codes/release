#if Server
    extension Release.Server {
        public struct Outcome: Sendable, Equatable {
            public let commit: Git.Object.ID

            public let image: OCI.Distribution.Reference

            public let previous: OCI.Distribution.Reference?

            public let pins: Pins

            public let held: [Package.Resolution.Reference.Identity]

            public init(
                commit: Git.Object.ID,
                image: OCI.Distribution.Reference,
                previous: OCI.Distribution.Reference?,
                pins: Pins,
                held: [Package.Resolution.Reference.Identity] = []
            ) {
                self.commit = commit
                self.image = image
                self.previous = previous
                self.pins = pins
                self.held = held
            }
        }
    }
#endif
