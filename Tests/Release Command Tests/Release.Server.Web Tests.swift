#if Command
    import Byte
    import HTTP
    import HTTP_Client
    import Release_Test_Support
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
            let answer = Release.Server.Web.answer(.init(status: .init(200), content: [Byte](utf8: "ok")))
            #expect(answer == .init(status: .init(200), body: "ok"))
            #expect(Release.Server.Web.answer(.init(status: .init(204))).body.isEmpty)
        }

        @Test(arguments: [Release.Server.Question.Route.loopback, .network])
        func `a server that does not listen gives no status, and says why`(_ route: Release.Server.Question.Route) async throws {
            let answer = await Release.Server.Web.network.ask(.init(address: try .init("http://127.0.0.1:1/"), route: route, timeout: .seconds(5)))
            #expect(answer.status == nil)
            #expect(!answer.failure.isEmpty)
        }

        @Test
        func `the answer of a server is the one its client received to the question`() async throws {
            let web = Release.Server.Web.asking { question in
                HTTP.Client { request throws(HTTP.Client.Error) in
                    .init(status: .init(200), content: [Byte](utf8: "\(request.method) \(question.body ?? "")"))
                }
            }
            let answer = await web.ask(.init(method: .post, address: try .init("https://product.example/mcp"), body: "{}"))
            #expect(answer == .init(status: .init(200), body: "POST {}"))
        }

        @Test
        func `an answer has a status or says why it has none, and never both`() async throws {
            let question = Release.Server.Question(address: try .init("http://127.0.0.1:1/"), route: .loopback, timeout: .seconds(5))
            #expect(await Release.Server.Web.Laws.reason(.network, question))
            let answering = Release.Server.Web.asking { _ in HTTP.Client { _ throws(HTTP.Client.Error) in .init(status: .init(200)) } }
            #expect(await Release.Server.Web.Laws.reason(answering, question))
            #expect(await !Release.Server.Web.Laws.reason(.init { _ in .init(status: nil) }, question))
            #expect(await !Release.Server.Web.Laws.reason(.init { _ in .init(status: .ok, failure: "refused") }, question))
        }
    }
#endif
