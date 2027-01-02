#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Notarization Tests` {
        final class Notary: Sendable {
            // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
            let seen = Mutex(false)

            var notarization: Release.App.Notarization {
                .init(
                    ready: { _ in nil },
                    notarize: { _ in self.seen.withLock { $0 = true } },
                    staple: { _ throws(Release.App.Failure) in
                        guard self.seen.withLock({ $0 }) else { throw .init("there is no ticket") }
                    }
                )
            }
        }

        @Test
        func `a ticket is stapled only to an app that was notarized`() async throws {
            #expect(try await Release.App.Notarization.Laws.ticket(Notary().notarization, "/out/Example.app", in: "/out/Example.zip"))
            let silent = Release.App.Notarization(
                answering: Interface.Replaced(Notary().notarization, Release.App.Notarization.Staple.self) { _ throws(Release.App.Failure) in }
            )
            #expect(try await !Release.App.Notarization.Laws.ticket(silent, "/out/Example.app", in: "/out/Example.zip"))
            let idle = Release.App.Notarization(
                answering: Interface.Replaced(Notary().notarization, Release.App.Notarization.Notarize.self) { _ throws(Release.App.Failure) in }
            )
            await #expect(throws: Release.App.Failure("there is no ticket")) {
                try await Release.App.Notarization.Laws.ticket(idle, "/out/Example.app", in: "/out/Example.zip")
            }
        }
    }
#endif
