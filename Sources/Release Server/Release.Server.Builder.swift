#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Builder: Builder.Interface, Sendable {
            public protocol Interface {
                func resolve() throws(Release.Server.Cause) -> [Release.Server.Pin]

                func build() throws(Release.Server.Cause)

                func test() throws(Release.Server.Cause) -> [Swift.String]
            }
        }
    }
#endif
