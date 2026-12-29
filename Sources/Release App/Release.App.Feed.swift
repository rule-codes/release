#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Feed: Feed.Interface, Sendable {
            public protocol Interface {
                func ready() -> Swift.String?

                func builds(in feed: Swift.String, except version: Version.Tools) -> [Swift.String]

                func previous(in feed: Swift.String, except version: Version.Tools) -> Release.App.Published?

                func offer(_ item: Release.App.Feed.Item, in feed: Swift.String?) throws(Release.App.Failure) -> Swift.String

                func signature(update: Path::Path) throws(Release.App.Failure) -> Swift.String

                func sign(feed: Path::Path) throws(Release.App.Failure)

                func upgrade(installed: Swift.String, offered: [Swift.String]) -> Swift.String
            }
        }
    }
#endif
