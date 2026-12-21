#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Web: Web.Interface, Sendable {
            public protocol Interface {
                func ask(_ question: Release.Server.Question) async -> Release.Server.Answer
            }
        }
    }
#endif
