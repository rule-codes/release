#if App
    public import Release_App

    extension Release.App.Archive {
        public enum Laws {}
    }

    extension Release.App.Archive.Laws {
        public static func place(
            _ archive: Release.App.Archive,
            _ request: Release.App.Archive.Request,
            as method: Release.App.Archive.Method,
            to folder: Path::Path,
            exists: (Path::Path) -> Swift.Bool
        ) throws(Release.App.Failure) -> Swift.Bool {
            guard !exists(request.archive), !exists(folder) else { return false }
            try archive.build(request)
            guard exists(request.archive), !exists(folder) else { return false }
            try archive.export(request.archive, as: method, to: folder)
            return exists(request.archive) && exists(folder)
        }
    }
#endif
