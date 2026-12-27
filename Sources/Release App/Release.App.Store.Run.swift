#if App
    import Kernel_File
    extension Release.App.Store {
        public struct Run: Sendable {
            public let build: Release.App.Build

            public let store: Release.App.Store

            public let repository: Path::Path

            public let machine: Release.App.Machine

            public let signing: Release.App.Signing

            public let archive: Release.App.Archive

            public let upload: Release.App.Upload

            public init?(
                build: Release.App.Build,
                repository: Path::Path,
                machine: Release.App.Machine,
                signing: Release.App.Signing,
                archive: Release.App.Archive,
                upload: Release.App.Upload
            ) {
                guard let store = build.app.store else { return nil }
                self.build = build
                self.store = store
                self.repository = repository
                self.machine = machine
                self.signing = signing
                self.archive = archive
                self.upload = upload
            }
        }
    }

    extension Release.App.Store.Run {
        var app: Release.App { build.app }

        var out: Path::Path { repository / (".build/app-release" as Path::Path) }

        var derived: Path::Path { out / ("DerivedData" as Path::Path) }

        func archived(_ platform: Release.App.Store.Platform) throws(Release.App.Failure) -> Path::Path {
            try Release.App.path("\(out.string)/\(app.name)-\(platform.rawValue).xcarchive")
        }

        public func gates() -> [Release.App.Gate] {
            Release.App.Check.all(app, Release.App.Direct.Run.facts(app, repository: repository, on: machine))
                .map { Release.App.Gate(name: $0.rule.rawValue, failure: $0.failure) }
                + Release.App.Direct.Run.repository(repository, on: machine)
                + [.init(name: "App Store Connect key", failure: upload.ready())]
        }

        public func prepare() throws(Release.App.Failure) {
            try machine.pin(repository)
            if let refusal = Release.App.Gate.refusal(gates()) { throw refusal }

            machine.log("versioning \(build.version) (\(build.number))")
            for path in app.versioned {
                let file = repository / path
                guard let versioned = machine.text(file).flatMap(build.versioned) else {
                    throw .init("\(path) has no MARKETING_VERSION or CURRENT_PROJECT_VERSION")
                }
                try machine.write(versioned, to: file)
            }

            machine.log("testing")
            try machine.execute(app.tests, in: repository)
            try machine.commitRelease("\(app.name) \(build.version), released \(build.day)", in: repository)

            defer { unregister() }
            machine.remove(out)
            try machine.create(out)
            let kept = try Release.App.path("\(machine.home.string)/Library/Developer/Xcode/Archives/\(build.day)")
            for platform in store.platforms {
                machine.log("archiving for \(platform.rawValue)")
                let archived = try archived(platform)
                try archive.build(
                    .init(workspace: repository / app.workspace, scheme: app.scheme, platform: platform, team: app.team, archive: archived, derived: derived)
                )
                try verify(archived, platform)
                machine.log("exporting for \(platform.rawValue)")
                try archive.export(archived, as: .appStore(team: app.team), to: try Release.App.path("\(out.string)/export-\(platform.rawValue)"))
                try machine.copy(archived, to: try Release.App.path("\(kept.string)/\(app.name) \(build.version) \(platform.rawValue).xcarchive"))
            }
            try machine.execute(["git", "tag", build.tag], in: repository)
            machine.log("prepared \(app.name) \(build.version) (\(build.number)): nothing uploaded")
        }

        func verify(_ archived: Path::Path, _ platform: Release.App.Store.Platform) throws(Release.App.Failure) {
            let bundle = try Release.App.path("\(archived.string)/Products/Applications/\(app.name).app")
            let info = machine.bytes(bundle / platform.info).flatMap { Release.App.Info(bytes: $0.map(\.bitPattern)) }
            var refusals = build.refusals(store: info)
            if platform == .macOS, signing.read(bundle)?.entitlements.contains("com.apple.security.app-sandbox") != true {
                refusals.append("the app is not sandboxed")
            }
            guard refusals.isEmpty else { throw .init("this archive must not ship:\n" + refusals.joined(separator: "\n")) }
        }

        public func unregister() {
            Release.App.Direct.Run.unregister(app, folders: [out], on: machine)
            machine.remove(derived)
        }

        public func publish() async throws(Release.App.Failure) {
            if let refusal = Release.App.Gate.refusal([.init(name: "App Store Connect key", failure: upload.ready())]) { throw refusal }
            let tags = try machine.execute(["git", "tag", "--points-at", "HEAD"], in: repository)
            guard tags.split(separator: "\n").contains(Substring(build.tag)) else {
                throw .init("HEAD is not the prepared \(build.tag); prepare first")
            }
            for platform in store.platforms where !machine.exists(try archived(platform)) {
                throw .init("nothing prepared for \(platform.rawValue); prepare first")
            }
            machine.log("pushing \(build.tag)")
            try machine.execute(["git", "push", "-q", "origin", "main", build.tag], in: repository)
            for platform in store.platforms {
                machine.log("uploading for \(platform.rawValue)")
                try await upload.send(try archived(platform), for: platform)
            }
            machine.log("uploaded \(app.name) \(build.version) (\(build.number))")
        }
    }
#endif
