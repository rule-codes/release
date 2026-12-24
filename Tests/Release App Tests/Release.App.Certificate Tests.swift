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
        func `a certificate with less than 30 days left refuses, and says when`() {
            #expect(Self.gates(now: "2027-01-10").last?.failure == "it expires on 2027-02-01; reissue it first")
        }

        @Test
        func `an expired certificate refuses`() {
            #expect(Self.gates(now: "2027-03-01").last?.failure != nil)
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
    }
#endif
