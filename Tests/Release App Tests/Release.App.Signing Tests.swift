#if App
    import Interface
    import Interface_Test_Support
    import Release_App
    import Release_Test_Support
    import Synchronization
    import Testing

    @Suite
    struct `Release.App.Signing Tests` {
        final class Signatures: Sendable {
            // SAFETY: a Mutex, not an actor: these closures are synchronous, and none awaits while it holds the state.
            let signed = Mutex<[Path::Path: Release.App.Signing.Signature]>([:])

            static let identities = ["TEAM000000", "TEAM000001"].map { team in
                Release.App.Signing.Identity(name: "Developer ID Application: Example (\(team))", team: team, expiry: nil)
            }

            init(_ signed: [Path::Path: Release.App.Signing.Signature] = [:]) { self.signed.withLock { $0 = signed } }

            func sign(_ path: Path::Path, as identity: Release.App.Signing.Identity, entitlements: [Swift.String]) {
                signed.withLock {
                    $0[path] = .init(authority: identity.name, team: identity.team, runtime: true, timestamped: true, entitlements: entitlements)
                }
            }

            var signing: Release.App.Signing {
                .init(
                    identities: { input in Self.identities.filter { $0.team == input.team } },
                    sign: { input in
                        let held = self.signed.withLock { $0[input.path]?.entitlements } ?? []
                        self.sign(input.path, as: input.identity, entitlements: input.keeping == .bundle ? held : [])
                    },
                    read: { input in self.signed.withLock { $0[input.path] } },
                    assess: { _ in }
                )
            }
        }

        @Test
        func `the identities of a team are of that team`() {
            let signing = Signatures().signing
            #expect(Release.App.Signing.Laws.identities(signing, team: "TEAM000000"))
            let all = Release.App.Signing(answering: Interface.Replaced(signing, Release.App.Signing.Identities.self) { _ in Signatures.identities })
            #expect(!Release.App.Signing.Laws.identities(all, team: "TEAM000000"))
        }

        @Test
        func `what was signed reads as signed by that identity`() throws {
            let signing = Signatures().signing
            #expect(try Release.App.Signing.Laws.signature(signing, "/out/example", as: Signatures.identities[1]))
            let idle = Release.App.Signing(answering: Interface.Replaced(Signatures().signing, Release.App.Signing.Sign.self) { _ throws(Release.App.Failure) in })
            #expect(try !Release.App.Signing.Laws.signature(idle, "/out/example", as: Signatures.identities[1]))
            let signatures = Signatures()
            let fixed = Release.App.Signing(
                answering: Interface.Replaced(signatures.signing, Release.App.Signing.Sign.self) { input throws(Release.App.Failure) in
                    signatures.sign(input.path, as: Signatures.identities[0], entitlements: [])
                }
            )
            #expect(try !Release.App.Signing.Laws.signature(fixed, "/out/example", as: Signatures.identities[1]))
        }

        @Test
        func `a bundle that is signed again keeps its entitlements`() throws {
            let sandboxed = Release.App.Signing.Signature(
                authority: nil,
                team: nil,
                runtime: true,
                timestamped: true,
                entitlements: ["com.apple.security.app-sandbox"]
            )
            let signatures = Signatures(["/out/Example.app": sandboxed])
            #expect(try Release.App.Signing.Laws.keeping(signatures.signing, "/out/Example.app", as: Signatures.identities[0]))
            let bare = Release.App.Signing(
                answering: Interface.Replaced(signatures.signing, Release.App.Signing.Sign.self) { input throws(Release.App.Failure) in
                    signatures.sign(input.path, as: input.identity, entitlements: [])
                }
            )
            #expect(try !Release.App.Signing.Laws.keeping(bare, "/out/Example.app", as: Signatures.identities[0]))
        }
    }
#endif
