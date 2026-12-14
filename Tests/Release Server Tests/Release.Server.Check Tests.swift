#if Server
    import Testing
    @testable import Release_Server

    extension Release.Server.Check {
        static let values = Release.Server.Check(
            database: "product-development",
            variable: "DATABASE_URL",
            environment: ["LOG_LEVEL": "debug", "ENVIRONMENT": "production", "PORT": "9090"],
            port: .init(8080),
            requests: [
                .init(path: "/"),
                .json(path: "/mcp", headers: ["Accept": "application/json"], body: #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#),
                .init(path: "/", host: .registeredName("docs.example.com")),
                .init(path: "/unserved", host: .registeredName("other.example.com"), status: 404),
            ]
        )
    }

    @Suite
    struct `Release.Server.Check Tests` {
        let remove = ["docker rm --force --volumes check-product-c1-server check-product-c1-database", "docker network rm check-product-c1"]

        @Test
        func `an image that answers every request as expected is pushed, and all the check started is removed first`() async throws {
            let stand = Stand(values: .values, image: .init(answers: ["/unserved": "404"]))
            _ = try await stand.release.run(stand.driver)
            let commands = stand.commands
            let from = try #require(commands.firstIndex { $0.hasPrefix("docker build") })
            let to = try #require(commands.firstIndex { $0.hasPrefix("docker push") })
            let curl = "curl --silent --output /dev/null --write-out %{http_code} --max-time 30 --request "
            #expect(
                Array(commands[(from + 1)..<to])
                    == remove + [
                        "docker network create check-product-c1",
                        "docker run --detach --name check-product-c1-database --network check-product-c1 --env POSTGRES_HOST_AUTH_METHOD=trust postgres:18",
                        "docker exec check-product-c1-database createdb --host 127.0.0.1 --username postgres product-development",
                        "docker run --detach --name check-product-c1-server --network check-product-c1 --platform linux/amd64 --publish 127.0.0.1::8080 --env DATABASE_URL=postgres://postgres@check-product-c1-database:5432/product-development?sslmode=disable --env PORT=8080 --env ENVIRONMENT=production --env LOG_LEVEL=debug ghcr.io/owner/product:c1",
                        "docker port check-product-c1-server 8080/tcp",
                        "curl --fail --silent --output /dev/null --max-time 5 http://127.0.0.1:4000/health",
                        curl + "GET http://127.0.0.1:4000/",
                        curl
                            + #"POST --header Accept: application/json --header Content-Type: application/json --data-binary {"jsonrpc":"2.0","id":1,"method":"tools/list"} http://127.0.0.1:4000/mcp"#,
                        curl + "GET --header Host: docs.example.com http://127.0.0.1:4000/",
                        curl + "GET --header Host: other.example.com http://127.0.0.1:4000/unserved",
                    ] + remove
            )
            #expect(stand.logs.contains("check: GET /unserved under other.example.com answers 404"))
        }

        @Test
        func `a request with another status than expected stops the release, names itself, and nothing is pushed`() async {
            let stand = Stand(values: .values, image: .init(answers: ["/mcp": "000"]))
            await #expect(
                throws: Release.Server.Failure.unchecked(
                    """
                    POST /mcp answers 000, not 200
                    GET /unserved under other.example.com answers 200, not 404
                    the server's last lines:
                    Fatal error: the stack ended
                    """
                )
            ) { try await stand.release.run(stand.driver) }
            let commands = stand.commands
            #expect(!commands.contains { $0.hasPrefix("docker push") || $0.contains("deploy.sh") })
            #expect(Array(stand.steps.suffix(2)) == remove)
        }

        @Test
        func `each address the image's sitemap names is asked, and one that does not answer 200 stops the release`() async {
            let mapped = Release.Server.Check(database: "product", variable: "DATABASE_URL", requests: [.init(path: "/")], map: "/sitemap.xml")
            let sitemap = "<urlset><url><loc>https://example.com/</loc></url><url><loc>https://example.com/pricing</loc></url><url><loc>https://example.com</loc></url></urlset>"
            #expect(Release.Server.Check.addresses(in: sitemap) == ["/", "/pricing", "/"])
            let stand = Stand(values: mapped, image: .init(answers: ["/pricing": "308"], map: sitemap))
            await #expect(throws: Release.Server.Failure.unchecked("GET /pricing answers 308, not 200\nthe server's last lines:\nFatal error: the stack ended")) {
                try await stand.release.run(stand.driver)
            }
            let empty = Stand(values: mapped, image: .init())
            await #expect(throws: Release.Server.Failure.unchecked("/sitemap.xml names no address\nthe server's last lines:\nFatal error: the stack ended")) {
                try await empty.release.run(empty.driver)
            }
        }

        @Test
        func `a database is tried for until PostgreSQL takes it`() async throws {
            let stand = Stand(values: .values, image: .init(answers: ["/unserved": "404"], creations: 7))
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.filter { $0.hasPrefix("docker exec") }.count == 8)
        }

        @Test
        func `a database that is never created starts no image, and what was started is removed`() async {
            let stand = Stand(values: .values, image: .init(creations: .max))
            await #expect(throws: Release.Server.Failure.self) { try await stand.release.run(stand.driver) }
            let commands = stand.commands
            #expect(commands.filter { $0.hasPrefix("docker exec") }.count == Release.Server.Check.creations)
            #expect(!commands.contains { $0.hasPrefix("docker run --detach --name check-product-c1-server") })
            #expect(Array(stand.steps.suffix(2)) == remove)
        }

        @Test
        func `a server that becomes healthy late is waited for`() async throws {
            let stand = Stand(values: .values, image: .init(answers: ["/unserved": "404"], waits: 30))
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.filter { $0.hasSuffix("http://127.0.0.1:4000/health") }.count == 31)
        }

        @Test
        func `a server that never becomes healthy is asked no request and is removed`() async {
            let stand = Stand(values: .values, image: .init(waits: .max))
            await #expect(throws: Release.Server.Failure.unchecked("/health did not answer 200 in 120 tries\nthe server's last lines:\nFatal error: the stack ended")) {
                try await stand.release.run(stand.driver)
            }
            let commands = stand.commands
            #expect(commands.filter { $0.hasSuffix("http://127.0.0.1:4000/health") }.count == Release.Server.Check.waits)
            #expect(!commands.contains { $0.contains("--write-out") || $0.hasPrefix("docker push") })
            #expect(Array(stand.steps.suffix(2)) == remove)
        }

        @Test
        func `a server that stopped is not waited for`() async {
            let stand = Stand(values: .values, image: .init(running: false))
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server's last lines:\nFatal error: the stack ended")) {
                try await stand.release.run(stand.driver)
            }
            #expect(stand.commands.filter { $0.hasSuffix("http://127.0.0.1:4000/health") }.count == 1)
            #expect(Array(stand.steps.suffix(2)) == remove)
        }

        @Test
        func `a server that stopped before its port was read is reported as stopped, not as unpublished`() async {
            let stand = Stand(values: .values, image: .init(running: false, published: false))
            await #expect(throws: Release.Server.Failure.unchecked("the server stopped before /health answered\nthe server's last lines:\nFatal error: the stack ended")) {
                try await stand.release.run(stand.driver)
            }
            #expect(!stand.commands.contains { $0.hasSuffix("http://127.0.0.1:4000/health") })
            #expect(Array(stand.steps.suffix(2)) == remove)
        }

        @Test
        func `a server that is not published on its port is reported so`() async {
            let stand = Stand(values: .values, image: .init(published: false))
            await #expect(
                throws: Release.Server.Failure.unchecked(
                    "the image does not answer on port 8080:\nno public port '8080/tcp' published\nthe server's last lines:\nFatal error: the stack ended"
                )
            ) { try await stand.release.run(stand.driver) }
        }

        @Test
        func `a server that gives no values starts nothing before the push`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            #expect(!stand.commands.contains { $0.hasPrefix("docker run --detach") || $0.hasPrefix("docker network") })
        }

        @Test
        func `a check's names in Docker hold only what Docker takes`() {
            let names = Release.Server.Check.Names("Identity Server/é-c1")
            #expect(names == Release.Server.Check.Names("Identity-Server---c1"))
            #expect(names.network == "check-Identity-Server---c1")
            #expect(names.database == "check-Identity-Server---c1-database")
            #expect(names.server == "check-Identity-Server---c1-server")
        }

        @Test
        func `a JSON post keeps a content type the server gives`() {
            let request = Release.Server.Check.Request.json(path: "/rpc", headers: ["Content-Type": "application/json-rpc"], body: "{}", status: 202)
            #expect(request.arguments(at: "127.0.0.1:1") == ["--request", "POST", "--header", "Content-Type: application/json-rpc", "--data-binary", "{}", "http://127.0.0.1:1/rpc"])
            #expect(request.name == "POST /rpc")
        }
    }
#endif
