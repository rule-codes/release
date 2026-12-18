#if Server
    import IETF_RFC_8259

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
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(resolved.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return []
            }
            return (value["pins"]?.array ?? []).compactMap { pin in
                guard
                    let identity = pin["identity"]?.string,
                    let revision = pin["state"]?["revision"]?.string.flatMap(Git.Object.ID.init(rawValue:))
                else { return nil }
                return Self(identity: .init(_unchecked: identity), revision: revision)
            }
        }

        package static func location(of identity: Swift.String, in resolved: Swift.String) -> Swift.String? {
            guard let value = try? IETF.RFC.`8259`.Decode.parse(Swift.Array(resolved.utf8).map(Byte.init(bitPattern:))) else { return nil }
            return (value["pins"]?.array ?? []).first { $0["identity"]?.string == identity }?["location"]?.string
        }

        public static func moved(from before: [Self], to after: [Self]) -> [Swift.String] {
            after.compactMap { pin in
                let earlier = before.first { $0.identity == pin.identity }
                guard earlier?.revision != pin.revision else { return nil }
                let was = earlier.map { Release.Server.abbreviated($0.revision) } ?? "new"
                return "\(pin.identity.underlying): \(was) → \(Release.Server.abbreviated(pin.revision))"
            }
        }
    }
#endif
