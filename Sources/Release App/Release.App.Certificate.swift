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
            return [
                .init(name: name, failure: nil),
                .init(name: "\(name) has 30 days left", failure: failure(expiry: identity.expiry, now: now)),
            ]
        }

        static func failure(expiry: Time.Instant?, now: Time.Instant) -> Swift.String? {
            guard let expiry else { return "its expiry could not be read" }
            guard now.duration(to: expiry) > margin else {
                var day = "\(expiry.seconds)"
                do { day = "\(try ISO.`8601`.`1`.CalendarDate(expiry, in: .utc))" } catch {}
                return "it expires on \(day); reissue it first"
            }
            return nil
        }
    }
#endif
