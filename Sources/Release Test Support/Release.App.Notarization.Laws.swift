#if App
    public import Release_App

    extension Release.App.Notarization {
        public enum Laws {}
    }

    extension Release.App.Notarization.Laws {
        public static func ticket(
            _ notarization: Release.App.Notarization,
            _ app: Path::Path,
            in archive: Path::Path
        ) async throws(Release.App.Failure) -> Swift.Bool {
            do throws(Release.App.Failure) {
                try await notarization.staple(app)
                return false
            } catch {
                try await notarization.notarize(archive)
                try await notarization.staple(app)
                return true
            }
        }
    }
#endif
