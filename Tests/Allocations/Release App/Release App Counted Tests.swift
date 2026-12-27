#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Release_App
    import Testing

    extension Allocations {
        private static func app() throws -> Release.App {
            try Release.App(
                identifier: "listed",
                name: "Listed",
                team: "TEAM000000",
                distribution: .store(.init(platforms: [.macOS])),
                bundle: "com.example.listed",
                summary: "Listed."
            )
        }

        @Test
        func `Release.App.Build.init(app:version:day:fixes:released:) by hand`() throws {
            let app = try Self.app()
            let version = try #require(Version.Tools(parsing: "1.0"))
            let day = try #require(ISO.`8601`.`1`.CalendarDate(extended: "2026-11-03"))
            let released = ["20261103", "20261103.1", "20261102"]
            Self.record("Release.App.Build.init(app:version:day:fixes:released:)", expected: 2) {
                Benchmark.consume(Release.App.Build(app: app, version: version, day: day, released: released))
            }
        }

        @Test
        func `Release.App.Build.versioned(project:) by hand`() throws {
            let app = try Self.app()
            let version = try #require(Version.Tools(parsing: "1.0"))
            let day = try #require(ISO.`8601`.`1`.CalendarDate(extended: "2026-11-03"))
            let build = try #require(Release.App.Build(app: app, version: version, day: day))
            let project = "MARKETING_VERSION = 0.9;\nCURRENT_PROJECT_VERSION = 20261001;\n"
            Self.record("Release.App.Build.versioned(project:)", expected: 524) {
                Benchmark.consume(build.versioned(project: project))
            }
        }
    }
#endif
