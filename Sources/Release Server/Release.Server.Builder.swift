#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Builder: Builder.Interface, Sendable {
            public protocol Interface {
                func resolve(only: [Package.Resolution.Reference.Identity]) throws(Release.Server.Cause) -> [Release.Server.Pin]

                func fetch() throws(Release.Server.Cause)

                func clear()

                func build() throws(Release.Server.Cause)

                func page() throws(Release.Server.Cause)

                func test(environment: [Environment.Name: Swift.String]) throws(Release.Server.Cause)

                func require(_ test: Release.Server.Test, environment: [Environment.Name: Swift.String]) throws(Release.Server.Cause)
            }
        }
    }
#endif
