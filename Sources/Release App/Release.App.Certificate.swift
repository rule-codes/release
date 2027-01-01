#if App
    extension Release.App {
        public enum Certificate {}
    }

    extension Release.App.Certificate {
        public static let margin: Swift.Duration = .seconds(30 * 24 * 60 * 60)

        public static let name = "Developer ID certificate"

        public static func gates(_ identities: [Release.App.Signing.Identity], team: Swift.String, now: Time.Instant) -> [Release.App.Gate] {
            guard let identity = identities.first(where: { $0.team == team }) else {
                return [.init(name: name, failure: "no Developer ID Application certificate for \(team) in the keychain")]
            }
            return [.init(name: name, failure: nil), gate(expiry: identity.expiry, now: now)]
        }

        static func gate(expiry: Time.Instant?, now: Time.Instant) -> Release.App.Gate {
            let current = "\(name) is current"
            guard let expiry else { return .init(name: current, failure: "its expiry could not be read") }
            guard now < expiry else { return .init(name: current, failure: "it expired on \(day(expiry)); reissue it first") }
            guard now.duration(to: expiry) <= margin else { return .init(name: current, failure: nil) }
            return .init(name: current, failure: nil, warning: "it expires on \(day(expiry)); reissue it soon")
        }

        static func day(_ instant: Time.Instant) -> Swift.String {
            do { return "\(try ISO.`8601`.`1`.CalendarDate(instant, in: .utc))" } catch { return "\(instant.seconds)" }
        }
    }
#endif
