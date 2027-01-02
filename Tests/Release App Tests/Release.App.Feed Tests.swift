#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Testing
    import Time

    @Suite
    struct `Release.App.Feed Tests` {
        static let feed = Release.App.Feed(
            ready: { _ in nil },
            builds: { input in entries(input.feed, except: input.version).map(\.build) },
            previous: { input in entries(input.feed, except: input.version).first },
            offer: { input in "\(input.item.version) \(input.item.build)\n" + (input.feed ?? "") },
            signature: { _ in "" },
            sign: { _ in },
            upgrade: { _ in "" }
        )

        static func entries(_ feed: Swift.String, except version: Version.Tools?) -> [Release.App.Published] {
            feed.split(separator: "\n").compactMap { line in
                let fields = line.split(separator: " ")
                guard fields.count == 2, let stated = Version.Tools(parsing: Swift.String(fields[0])), stated != version else { return nil }
                return .init(version: stated, build: Swift.String(fields[1]))
            }
        }

        static func item(_ version: Swift.String, _ build: Swift.String) throws -> Release.App.Feed.Item {
            .init(
                name: "Example",
                version: .v(version),
                build: build,
                date: Time.Instant(secondsSinceUnixEpoch: 0),
                minimum: "15.0",
                notes: nil,
                url: try .init("https://example.com/Example-\(version).zip"),
                signature: "signature"
            )
        }

        @Test
        func `a feed holds each item offered to it`() throws {
            let (first, second) = (try Self.item("1.0", "20261101"), try Self.item("1.1", "20261102"))
            #expect(try Release.App.Feed.Laws.offering(Self.feed, first, then: second))
            let only = Release.App.Feed(
                answering: Interface.Replaced(Self.feed, Release.App.Feed.Offer.self) { input throws(Release.App.Failure) in "\(input.item.version) \(input.item.build)\n" }
            )
            #expect(try !Release.App.Feed.Laws.offering(only, first, then: second))
            let all = Release.App.Feed(
                answering: Interface.Replaced(Self.feed, Release.App.Feed.Builds.self) { input in Self.entries(input.feed, except: nil).map(\.build) }
            )
            #expect(try !Release.App.Feed.Laws.offering(all, first, then: second))
        }

        @Test
        func `the release before a version is never that version`() throws {
            let (first, second) = (try Self.item("1.0", "20261101"), try Self.item("1.1", "20261102"))
            #expect(try Release.App.Feed.Laws.previous(Self.feed, first, then: second))
            let newest = Release.App.Feed(
                answering: Interface.Replaced(Self.feed, Release.App.Feed.Previous.self) { input in Self.entries(input.feed, except: nil).first }
            )
            #expect(try !Release.App.Feed.Laws.previous(newest, first, then: second))
        }
    }
#endif
