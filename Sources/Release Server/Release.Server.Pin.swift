#if Server
    import Package_Manager
    import Package_Manager_Model

    extension Release.Server {
        public struct Pin: Sendable, Equatable {
            public let identity: Package.Resolution.Reference.Identity

            public let revision: Git.Object.ID

            public init(identity: Package.Resolution.Reference.Identity, revision: Git.Object.ID) {
                self.identity = identity
                self.revision = revision
            }
        }
    }

    extension Release.Server.Pin {
        public static func pins(in resolved: Swift.String) -> [Self] {
            let file: Package.Resolved
            do { file = try Package.Resolved(parsing: resolved) } catch { return [] }
            return file.pins.compactMap { pin in
                Git.Object.ID(rawValue: pin.state.revision).map { Self(identity: pin.identity, revision: $0) }
            }
        }

        public static func moved(from before: [Self], to after: [Self]) -> [Swift.String] {
            let byIdentity = Swift.Dictionary(before.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
            return after.compactMap { pin in
                let earlier = byIdentity[pin.identity]
                guard earlier?.revision != pin.revision else { return nil }
                let was = earlier.map { Release.Server.abbreviated($0.revision) } ?? "new"
                return "\(pin.identity.underlying): \(was) → \(Release.Server.abbreviated(pin.revision))"
            }
        }
    }
#endif
