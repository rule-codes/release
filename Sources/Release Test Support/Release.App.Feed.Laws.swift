#if App
    public import Release_App

    extension Release.App.Feed {
        public enum Laws {}
    }

    extension Release.App.Feed.Laws {
        public static func offering(
            _ feed: Release.App.Feed,
            _ first: Release.App.Feed.Item,
            then second: Release.App.Feed.Item
        ) throws(Release.App.Failure) -> Swift.Bool {
            guard first.version != second.version, first.build != second.build else { return false }
            let one = try feed.offer(first, in: nil)
            let both = try feed.offer(second, in: one)
            return feed.builds(in: one, except: first.version).isEmpty
                && feed.builds(in: one, except: second.version) == [first.build]
                && feed.builds(in: both, except: first.version) == [second.build]
                && feed.builds(in: both, except: second.version) == [first.build]
        }

        public static func previous(
            _ feed: Release.App.Feed,
            _ first: Release.App.Feed.Item,
            then second: Release.App.Feed.Item
        ) throws(Release.App.Failure) -> Swift.Bool {
            guard first.version != second.version else { return false }
            let one = try feed.offer(first, in: nil)
            let both = try feed.offer(second, in: one)
            return feed.previous(in: one, except: first.version) == nil
                && feed.previous(in: both, except: second.version) == .init(version: first.version, build: first.build)
        }
    }
#endif
