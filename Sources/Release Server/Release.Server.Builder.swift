#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Builder: Builder.Interface, Sendable {
            public protocol Interface {
                func resolve(only: [Swift.String]) throws(Release.Server.Cause) -> [Release.Server.Pin]

                func fresh(_ subject: Swift.String, within hours: Swift.Int) -> Swift.Bool

                func build() throws(Release.Server.Cause)

                func test() throws(Release.Server.Cause) -> [Swift.String]
            }
        }
    }
#endif
