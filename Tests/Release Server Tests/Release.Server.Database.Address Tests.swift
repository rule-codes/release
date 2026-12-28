#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Database.Address Tests` {
        static let text = "postgresql://us%3Aer:s%40fe%2F1@db.example:6432/data"

        @Test
        func `an address is read into the settings PostgreSQL's programs take, with TLS unless it names a mode`() throws {
            #expect(
                try Release.Server.Database.Address(Self.text).settings
                    == ["PGHOST": "db.example", "PGPORT": "6432", "PGUSER": "us:er", "PGPASSWORD": "s@fe/1", "PGDATABASE": "data", "PGSSLMODE": "require"]
            )
            #expect(
                try Release.Server.Database.Address("postgres://me@[::1]?sslmode=disable").settings
                    == ["PGHOST": "::1", "PGPORT": "5432", "PGUSER": "me", "PGSSLMODE": "disable"]
            )
        }

        @Test(arguments: ["", "s3cret", "postgres://a s3cret@db.example/data", "https://me:s3cret@db.example/data", "postgres://db.example/s3cret", "postgres://me:%FFs3cret@db.example/data"])
        func `what is no address of PostgreSQL is refused, and not shown`(_ text: String) {
            let cause = #expect(throws: Release.Server.Cause.self) { try Release.Server.Database.Address(text) }
            #expect(cause?.text.contains("s3cret") == false)
        }

        @Test
        func `an address shows nothing of itself, and is taken out of what a program says`() throws {
            let address = try Release.Server.Database.Address(Self.text)
            var dumped = ""
            dump(address, to: &dumped)
            for shown in ["\(address)", String(reflecting: address), "\([address])", dumped] {
                for part in ["db.example", "us:er", "s@fe/1", "data\""] { #expect(!shown.contains(part)) }
            }
            #expect(
                address.withheld(from: "pg_dump: error: connection to server at \"db.example\" (192.0.2.1) failed\npg_dump: hint: none")
                    == "(a line that names the database's address is not shown)\npg_dump: hint: none"
            )
        }
    }
#endif
