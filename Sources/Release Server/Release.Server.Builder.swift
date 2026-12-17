#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Builder: Builder.Interface, Sendable {
            public protocol Interface {
                func resolve(only: [Package.Resolution.Reference.Identity]) throws(Release.Server.Cause) -> [Release.Server.Pin]

                func fresh(_ subject: Swift.String, within span: Swift.Duration) -> Swift.Bool

                func build() throws(Release.Server.Cause)

                func test(environment: [Environment.Name: Swift.String]) throws(Release.Server.Cause) -> [Swift.String]
            }
        }
    }
#endif
