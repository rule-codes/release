#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Check.Request Tests` {
        @Test
        func `a request names its query and its host, and is asked under them`() throws {
            let request = Release.Server.Check.Request(path: ["a"], query: try .init("b=c"), host: try .init("other.example"))
            #expect(request.name == "GET /a?b=c under other.example")
            #expect(try request.question(under: .init("https://product.example")).address.description == "https://other.example/a?b=c")
        }

        @Test
        func `an origin that names no scheme is asked over https`() throws {
            #expect(try Release.Server.Check.Request(path: ["a"]).question(under: .init("//product.example")).address.description == "https://product.example/a")
        }

        @Test
        func `a request under an origin without a host names none`() throws {
            let request = Release.Server.Check.Request(path: ["a"])
            #expect(try request.question(under: .init("file:///x")).address.description == "file:///a")
            #expect(try request.question(under: .init("/x")).address.description == "https:///a")
        }

        @Test
        func `an address of the sitemap without a path is the root`() {
            #expect(Release.Server.Check.addresses(in: "<loc>https://product.example</loc><loc>%</loc><loc>").count == 1)
        }
    }
#endif
