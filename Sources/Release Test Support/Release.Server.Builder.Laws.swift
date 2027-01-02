#if Server
    public import Release_Server

    extension Release.Server.Builder {
        public enum Laws {}
    }

    extension Release.Server.Builder.Laws {
        public static func proof(
            _ builder: Release.Server.Builder,
            _ test: Release.Server.Test,
            without absent: Release.Server.Test
        ) throws(Release.Server.Cause) -> Swift.Bool {
            try builder.require(test, environment: [:])
            do throws(Release.Server.Cause) {
                try builder.require(absent, environment: [:])
                return false
            } catch {
                return true
            }
        }

        public static func update(
            _ builder: Release.Server.Builder,
            only identity: Package.Resolution.Reference.Identity,
            from pins: [Release.Server.Pin]
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let others = Swift.Set(pins.filter { $0.identity != identity })
            guard !others.isEmpty, others.count < pins.count else { return false }
            return others.isSubset(of: try builder.resolve(only: [identity]))
        }
    }
#endif
