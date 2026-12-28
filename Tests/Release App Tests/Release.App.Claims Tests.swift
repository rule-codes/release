#if App
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Claims Tests` {
        static let toml = """
            # A comment.
            [[claim]]
            id = "names-test"
            says = "Names the test"
            tests = ["Report Tests/names it"]

            [[claim]]
            id = "quits"
            says = "Quits it"
            tests = [
                "Monitor Tests/quits it",
                "Monitor Tests/kills it",
            ]
            """

        static func events(_ tests: [(suite: Swift.String, name: Swift.String, symbol: Swift.String?)]) -> Swift.String {
            var lines: [Swift.String] = []
            for (index, test) in tests.enumerated() {
                let suite = "Module.`\(test.suite)`"
                let id = "\(suite)/`\(test.name)`()/\(test.suite).swift:\(index):1"
                lines.append(#"{"kind":"test","payload":{"id":"\#(suite)","kind":"suite","displayName":"\#(test.suite)"},"version":"6.4.0"}"#)
                lines.append(#"{"kind":"test","payload":{"id":"\#(id)","kind":"function","displayName":"\#(test.name)"},"version":"6.4.0"}"#)
                if let symbol = test.symbol {
                    lines.append(
                        #"{"kind":"event","payload":{"kind":"testEnded","testID":"\#(id)","messages":[{"symbol":"\#(symbol)","text":"done"}]},"version":"6.4.0"}"#
                    )
                }
            }
            return lines.joined(separator: "\n")
        }

        static let passing: [(suite: Swift.String, name: Swift.String, symbol: Swift.String?)] = [
            ("Report Tests", "names it", "pass"), ("Monitor Tests", "quits it", "pass"), ("Monitor Tests", "kills it", "pass"),
        ]

        @Test
        func `a claims file reads back as its claims`() throws {
            let claims = try Release.App.Claims(toml: Self.toml)
            #expect(
                claims.list == [
                    .init(id: "names-test", says: "Names the test", tests: ["Report Tests/names it"]),
                    .init(id: "quits", says: "Quits it", tests: ["Monitor Tests/quits it", "Monitor Tests/kills it"]),
                ]
            )
        }

        @Test(arguments: [
            "",
            "id = \"early\"",
            "[[claim]]\nsays = \"x\"\ntests = [\"a/b\"]",
            "[[claim]]\nid = \"x\"\ntests = [\"a/b\"]",
            "[[claim]]\nid = \"x\"\nsays = \"y\"",
            "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\n]",
            "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\n\"a/b\"",
            "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\"]\n[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\"]",
            "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\"]\nlimit = \"\"",
            "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\", 1]",
            "claim = [1]",
            "title = \"x\"\n[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\"]",
            "[[claim]]\nid = \"x\"\nsaid = \"y\"\ntests = [\"a/b\"]",
        ])
        func `a claims file that says less or other than it must is refused`(_ toml: Swift.String) {
            #expect(throws: Release.App.Claims.Unreadable.self) { try Release.App.Claims(toml: toml) }
        }

        @Test
        func `a claims file may use every form of string and list that TOML has`() throws {
            let toml = """
                [[claim]]
                id = 'x' # literal
                says = "a \\"quote\\""
                tests = ["a/b", "c/d"]
                limit = \"""
                on macOS\"""
                """
            #expect(try Release.App.Claims(toml: toml).list == [.init(id: "x", says: "a \"quote\"", tests: ["a/b", "c/d"], limit: "on macOS")])
        }

        @Test
        func `text that is no TOML is refused with its line and column`() {
            let error = #expect(throws: Release.App.Claims.Unreadable.self) { try Release.App.Claims(toml: "[[claim]]\nid = x") }
            #expect(error?.description == "claims.toml 2:6: this is not a value")
        }

        @Test
        func `every named test that ran and passed proves its claim`() throws {
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: Self.events(Self.passing)).isEmpty)
        }

        @Test
        func `a claim whose test is missing is not proven`() throws {
            let events = Self.events(Self.passing.filter { $0.name != "kills it" })
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: events) == ["quits: Monitor Tests/kills it: no such test"])
        }

        @Test
        func `the same test name in another suite proves nothing`() throws {
            let events = Self.events([("Report Tests", "names it", "pass"), ("Monitor Tests", "quits it", "pass"), ("Other Tests", "kills it", "pass")])
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: events) == ["quits: Monitor Tests/kills it: no such test"])
        }

        @Test(arguments: ["fail", "skip", "passWithKnownIssue"])
        func `a test that ended any other way than a pass proves nothing`(_ symbol: Swift.String) throws {
            let events = Self.events([("Report Tests", "names it", symbol), ("Monitor Tests", "quits it", "pass"), ("Monitor Tests", "kills it", "pass")])
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: events) == ["names-test: Report Tests/names it: did not pass"])
        }

        @Test
        func `a test that started and never ended proves nothing`() throws {
            let events = Self.events([("Report Tests", "names it", nil), ("Monitor Tests", "quits it", "pass"), ("Monitor Tests", "kills it", "pass")])
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: events) == ["names-test: Report Tests/names it: did not finish"])
        }

        @Test
        func `no test run at all proves nothing`() throws {
            #expect(try Release.App.Claims(toml: Self.toml).failures(events: "").count == 3)
        }

        @Test
        func `a test in a suite of a suite is named by the inner one`() throws {
            let events = """
                {"kind":"test","payload":{"id":"M.Outer","kind":"suite","displayName":"Outer"}}
                {"kind":"test","payload":{"id":"M.Outer/Inner","kind":"suite","displayName":"Inner"}}
                {"kind":"test","payload":{"id":"M.Outer/Inner/x()","kind":"function","displayName":"holds"}}
                {"kind":"event","payload":{"kind":"testEnded","testID":"M.Outer/Inner/x()","messages":[{"symbol":"pass"}]}}
                """
            let claims = Release.App.Claims(list: [.init(id: "c", says: "Holds", tests: ["Inner/holds"]), .init(id: "d", says: "Holds", tests: ["Outer/holds"])])
            #expect(claims.failures(events: events) == ["d: Outer/holds: no such test"])
        }

        @Test
        func `a claims file that breaks a rule names the claim and the rule`() {
            func said(_ toml: Swift.String) -> Swift.String? {
                #expect(throws: Release.App.Claims.Unreadable.self) { try Release.App.Claims(toml: toml) }?.description
            }
            let claim = "[[claim]]\nid = \"x\"\nsays = \"y\"\ntests = [\"a/b\"]\n"
            #expect(said(claim + "other = 1") == "x has a key that a claim does not know: other")
            #expect(said(claim + claim) == "x is claimed twice")
            #expect(said(claim + "[[claim]]\nsays = \"y\"") == "claim 2 has no id")
            #expect(said("claim = [1]") == "claim 1 is not a table")
        }

        @Test
        func `lines that are no test record are passed over, and an end without a message is no pass`() throws {
            let events = """
                no record
                {"kind":"test"}
                {"kind":"test","payload":{"kind":"function","id":"M/nameless()"}}
                {"kind":"test","payload":{"id":"M/x()","kind":"function","name":"x()"}}
                {"kind":"event","payload":{"kind":"testEnded","testID":"M/x()"}}
                {"kind":"event","payload":{"kind":"testStarted","testID":"M/y()","messages":[{"symbol":"pass"}]}}
                {"kind":"test","payload":{"id":"M/y()","kind":"function","name":"y()"}}
                """
            let claims = Release.App.Claims(list: [.init(id: "c", says: "Holds", tests: ["/x()", "/y()"])])
            #expect(claims.failures(events: events) == ["c: /x(): did not pass", "c: /y(): did not finish"])
        }

        @Test
        func `two tests of one name prove nothing, and the same test told twice is one`() {
            func events(_ ids: Swift.String...) -> Swift.String {
                ids.map { #"{"kind":"test","payload":{"id":"\#($0)","kind":"function","name":"x()"}}"# }.joined(separator: "\n")
                    + "\n" + #"{"kind":"event","payload":{"kind":"testEnded","testID":"A/x()","messages":[{"symbol":"pass"}]}}"#
            }
            let claims = Release.App.Claims(list: [.init(id: "c", says: "Holds", tests: ["/x()"])])
            #expect(claims.failures(events: events("A/x()", "B/x()")) == ["c: /x(): more than one test has this name"])
            #expect(claims.failures(events: events("A/x()", "A/x()")).isEmpty)
        }

        @Test
        func `the proof of an app counts the claims its tests prove`() throws {
            let proven = try Rehearsal()
            let proof = proven.app.proof(repository: proven.world.repository, on: proven.machine)
            #expect(proof.succeeded)
            #expect(proof.proven == 1)
            #expect(proof.failures.isEmpty)
            #expect(proof.limits == ["names-it: only on a Mac"])
            let failing = try Rehearsal { $0.symbol = "fail" }
            #expect(failing.app.proof(repository: failing.world.repository, on: failing.machine).failures == ["names-it: Report Tests/names it: did not pass"])
        }
    }
#endif
