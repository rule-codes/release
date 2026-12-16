#if Server
    import IETF_RFC_8259

    extension Release.Server {
        public struct Pin: Sendable, Equatable {
            public let identity: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a git commit as Package.resolved writes it, compared only for equality and shown as written.
            public let revision: Swift.String

            public init(
                identity: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: a git commit as Package.resolved writes it, compared only for equality and shown as written.
                revision: Swift.String
            ) {
                self.identity = identity
                self.revision = revision
            }
        }
    }

    extension Release.Server.Pin {
        public static func pins(in resolved: Swift.String) -> [Self] {
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(resolved.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return []
            }
            return (value["pins"]?.array ?? []).compactMap { pin in
                guard let identity = pin["identity"]?.string, let revision = pin["state"]?["revision"]?.string else { return nil }
                return Self(identity: identity, revision: revision)
            }
        }

        public static func moved(from before: [Self], to after: [Self]) -> [Swift.String] {
            after.compactMap { pin in
                let earlier = before.first { $0.identity == pin.identity }
                guard earlier?.revision != pin.revision else { return nil }
                return "\(pin.identity): \(earlier.map { Self.short($0.revision) } ?? "new") → \(Self.short(pin.revision))"
            }
        }

        static func short(_ revision: Swift.String) -> Swift.String { Swift.String(revision.prefix(7)) }
    }
#endif
