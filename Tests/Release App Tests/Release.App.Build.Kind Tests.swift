#if App
    import Release_App
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Build.Kind Tests` {
        static func build(_ rehearsal: Rehearsal, _ kind: Release.App.Build.Kind) throws(Release.App.Failure) -> Release.App.Build {
            try .init(app: rehearsal.app, version: .v("1.0.1"), kind: kind, repository: rehearsal.world.repository, site: nil, feed: nil, on: rehearsal.machine)
        }

        @Test
        func `a fix keeps the day of the features that the project states`() throws {
            #expect(try Self.build(Rehearsal(), .fix).number == "20261001.20261102")
        }

        @Test
        func `an app without a feed counts on from the build its project states`() throws {
            let rehearsal = try Rehearsal(.listed())
            let settings = "Hosts/Listed/Listed.xcodeproj/project.xcproj"
            #expect(try Self.build(rehearsal, .feature).number == "20261102")
            rehearsal.write(settings, #"{"MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "20261102"}"#)
            #expect(try Self.build(rehearsal, .feature).number == "20261102.1")
            rehearsal.write(settings, "{}")
            #expect(try Self.build(rehearsal, .feature).number == "20261102")
            #expect(throws: Release.App.Failure("\(settings) states no build to fix")) { try Self.build(rehearsal, .fix) }
        }

        @Test
        func `a release without a day, or a fix of features that are not older, is refused`() throws {
            let rehearsal = try Rehearsal()
            rehearsal.write("Hosts/Example/Example.xcodeproj/project.xcproj", #"{"CURRENT_PROJECT_VERSION": "20261102"}"#)
            #expect(throws: Release.App.Failure("a fix must fix features released before today")) { try Self.build(rehearsal, .fix) }
            rehearsal.world.state.withLock { $0.now = Time.Instant(secondsSinceUnixEpoch: .max) }
            #expect(throws: Release.App.Failure("today could not be read from the clock")) { try Self.build(rehearsal, .feature) }
        }
    }
#endif
