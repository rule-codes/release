#if App
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Certificate Tests` {
        static func instant(_ day: Swift.String) -> Time.Instant {
            Time.Instant(secondsSinceUnixEpoch: Int64(ISO.`8601`.`1`.CalendarDate(extended: day)!.daysSinceUnixEpoch) * 86_400 + 43_200)
        }

        static let identity = Release.App.Signing.Identity(
            name: "Developer ID Application: Example Person (TEAM000000)",
            team: "TEAM000000",
            expiry: Self.instant("2027-02-01")
        )

        static func gates(_ identities: [Release.App.Signing.Identity] = [Self.identity], now: Swift.String) -> [Release.App.Gate] {
            Release.App.Certificate.gates(identities, team: "TEAM000000", now: Self.instant(now))
        }

        @Test
        func `a certificate with more than 30 days left passes`() {
            #expect(Self.gates(now: "2026-11-04").allSatisfy { $0.failure == nil })
        }

        @Test
        func `a certificate with less than 30 days left warns, names the day and does not refuse`() {
            let gates = Self.gates(now: "2027-01-10")
            #expect(Release.App.Gate.refusal(gates) == nil)
            #expect(gates.last?.warning == "it expires on 2027-02-01; reissue it soon")
            #expect(Release.App.Gate.warnings(gates) == ["warning: Developer ID certificate is current: it expires on 2027-02-01; reissue it soon"])
        }

        @Test
        func `an expired certificate refuses, and says when`() {
            #expect(Self.gates(now: "2027-03-01").last?.failure == "it expired on 2027-02-01; reissue it first")
        }

        @Test
        func `an unreadable expiry refuses rather than passes`() {
            let unread = Release.App.Signing.Identity(name: Self.identity.name, team: "TEAM000000", expiry: nil)
            #expect(Self.gates([unread], now: "2026-11-04").last?.failure == "its expiry could not be read")
        }

        @Test
        func `another team's certificate does not count`() {
            let other = Release.App.Signing.Identity(name: "Developer ID Application: Someone (OTHER00000)", team: "OTHER00000", expiry: nil)
            let gates = Self.gates([other], now: "2026-11-04")
            #expect(gates.count == 1)
            #expect(gates[0].failure == "no Developer ID Application certificate for TEAM000000 in the keychain")
        }

        static func gate(expiry: Int64, now: Int64) -> Release.App.Gate? {
            let identity = Release.App.Signing.Identity(name: "Developer ID", team: "TEAM000000", expiry: Time.Instant(secondsSinceUnixEpoch: expiry))
            return Release.App.Certificate.gates([identity], team: "TEAM000000", now: Time.Instant(secondsSinceUnixEpoch: now)).last
        }

        @Test
        func `a certificate warns from exactly 30 days before it expires`() {
            #expect(Self.gate(expiry: 2_592_000, now: 0)?.warning == "it expires on 1970-01-31; reissue it soon")
            #expect(Self.gate(expiry: 2_592_001, now: 0)?.warning == nil)
        }

        @Test
        func `a certificate refuses from the instant it expires, and a second before only warns`() {
            #expect(Self.gate(expiry: 86_400, now: 86_400)?.failure == "it expired on 1970-01-02; reissue it first")
            #expect(Self.gate(expiry: 86_400, now: 86_399)?.failure == nil)
            #expect(Self.gate(expiry: 86_400, now: 86_399)?.warning != nil)
        }

        @Test
        func `an instant at the end of time is judged and does not crash`() {
            #expect(Self.gate(expiry: .max, now: .max)?.failure == "it expired on 9223372036854775807; reissue it first")
            #expect(Self.gate(expiry: .max, now: .min)?.failure == nil)
            #expect(Self.gate(expiry: .min, now: .max)?.failure == "it expired on -9223372036854775808; reissue it first")
        }
    }
#endif
