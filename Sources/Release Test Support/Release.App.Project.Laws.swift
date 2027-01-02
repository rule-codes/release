#if App
    public import Release_App

    extension Release.App.Project {
        public enum Laws {}
    }

    extension Release.App.Project.Laws {
        public static func targets(
            _ project: Release.App.Project,
            _ target: Swift.String,
            without absent: Swift.String,
            in path: Path::Path
        ) -> Swift.Bool {
            project.products(of: target, in: path) != nil && project.products(of: absent, in: path) == nil
        }

        public static func versions(
            _ project: Release.App.Project,
            _ build: Release.App.Build,
            in path: Path::Path,
            _ text: Swift.String,
            write: (Swift.String) throws(Release.App.Failure) -> Void
        ) throws(Release.App.Failure) -> Swift.Bool {
            guard let versioned = build.versioned(project: text) else { return false }
            try write(text)
            guard let before = project.settings(of: build.app.name, in: path), before["CURRENT_PROJECT_VERSION"] != build.number else { return false }
            try write(versioned)
            let after = project.settings(of: build.app.name, in: path)
            return after?["MARKETING_VERSION"] == "\(build.version)" && after?["CURRENT_PROJECT_VERSION"] == build.number
        }
    }
#endif
