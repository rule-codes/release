#if App
    public import Release_App

    extension Release.App.Cask {
        public enum Laws {}
    }

    extension Release.App.Cask.Laws {
        public static func contents(_ cask: Release.App.Cask, _ entry: Release.App.Cask.Entry) -> Swift.Bool {
            guard let text = cask.render(entry) else { return false }
            return text.contains(entry.sha256.hex) && text.contains("\(entry.build.version)")
        }
    }
#endif
