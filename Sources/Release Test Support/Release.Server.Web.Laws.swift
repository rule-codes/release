#if Server
    public import Release_Server

    extension Release.Server.Web {
        public enum Laws {}
    }

    extension Release.Server.Web.Laws {
        public static func reason(_ web: Release.Server.Web, _ question: Release.Server.Question) async -> Swift.Bool {
            let answer = await web.ask(question)
            return (answer.status == nil) != answer.failure.isEmpty
        }
    }
#endif
