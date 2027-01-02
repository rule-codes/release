#if App
    public import Release_App

    extension Release.App.Upload {
        public enum Laws {}
    }

    extension Release.App.Upload.Laws {
        public static func absence(
            _ upload: Release.App.Upload,
            _ archive: Path::Path,
            without absent: Path::Path,
            for platform: Release.App.Store.Platform
        ) async throws(Release.App.Failure) -> Swift.Bool {
            try await upload.send(archive, for: platform)
            do throws(Release.App.Failure) {
                try await upload.send(absent, for: platform)
                return false
            } catch {
                return true
            }
        }
    }
#endif
