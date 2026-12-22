#if Command
    import Byte
    import HTTP
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Web Tests` {
        @Test
        func `a question is asked as a request, and a response is read as an answer`() throws {
            let question = Release.Server.Question(method: .post, address: try .init("https://product.example/mcp"), body: "{}")
            let request = Release.Server.Web.request(question)
            #expect(request.method == .post)
            #expect(request.content?.map(\.bitPattern) == Array("{}".utf8))
            #expect(Release.Server.Web.request(.init(address: try .init("https://product.example/"))).content == nil)
            let answer = Release.Server.Web.answer(.init(status: .init(200), content: "ok".utf8.map(Byte.init(bitPattern:))))
            #expect(answer == .init(status: .init(200), body: "ok"))
            #expect(Release.Server.Web.answer(.init(status: .init(204))).body.isEmpty)
        }

        @Test(arguments: [Release.Server.Question.Route.loopback, .network])
        func `a server that does not listen gives no status, and says why`(_ route: Release.Server.Question.Route) async throws {
            let answer = await Release.Server.Web.network.ask(.init(address: try .init("http://127.0.0.1:1/"), route: route, timeout: .seconds(5)))
            #expect(answer.status == nil)
            #expect(!answer.failure.isEmpty)
        }
    }
#endif
