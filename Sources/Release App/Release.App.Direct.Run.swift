#if App
    import NIST_FIPS_180
    import File_System
    import Kernel_File
    extension Release.App.Direct {
        public struct Run: Sendable {
            public let build: Release.App.Build

            public let direct: Release.App.Direct

            public let repository: Path::Path

            public let tap: Swift.String

            public let publisher: Release.App.Publisher

            public let notes: Swift.String?

            public let machine: Release.App.Machine

            public let signing: Release.App.Signing

            public let notarization: Release.App.Notarization

            public let archive: Release.App.Archive

            public let feed: Release.App.Feed

            public let cask: Release.App.Cask

            public init?(
                build: Release.App.Build,
                repository: Path::Path,
                tap: Swift.String,
                publisher: Release.App.Publisher,
                notes: Swift.String?,
                machine: Release.App.Machine,
                signing: Release.App.Signing,
                notarization: Release.App.Notarization,
                archive: Release.App.Archive,
                feed: Release.App.Feed,
                cask: Release.App.Cask
            ) {
                guard let direct = build.app.direct else { return nil }
                self.build = build
                self.direct = direct
                self.repository = repository
                self.tap = tap
                self.publisher = publisher
                self.notes = notes
                self.machine = machine
                self.signing = signing
                self.notarization = notarization
                self.archive = archive
                self.feed = feed
                self.cask = cask
            }
        }
    }

    extension Release.App.Direct.Run {
        var app: Release.App { build.app }

        var site: Path::Path { publisher.site }

        var out: Path::Path { repository / (".build/app-release" as Path::Path) }

        var downloads: Path::Path { site / direct.site.downloads }

        var appcast: Path::Path { downloads / ("appcast.xml" as Path::Path) }

        var clean: Swift.String { "\(site) is clean" }

        var shared: Swift.Bool { site == repository }

        var beside: [Swift.String] { ["--", "."] + (direct.site.paths + ["Package.resolved" as Path::Path]).map { ":(exclude)\($0)" } }

        func unrelated() -> Release.App.Gate {
            let status = machine.run(["git", "status", "--porcelain"] + beside, in: repository)
            return .init(
                name: "only the site's files are uncommitted",
                failure: status.succeeded && status.output.isEmpty ? nil : "uncommitted changes outside the site's files"
            )
        }

        func tagged() throws(Release.App.Failure) -> Swift.Bool {
            guard shared else {
                let tags = try machine.execute(["git", "tag", "--points-at", "HEAD"], in: repository)
                return tags.split(separator: "\n").contains(Substring(build.tag))
            }
            return machine.succeeds(["git", "merge-base", "--is-ancestor", "refs/tags/\(build.tag)", "HEAD"], in: repository)
                && machine.succeeds(["git", "diff", "--quiet", "refs/tags/\(build.tag)", "HEAD"] + beside, in: repository)
        }

        func kept() throws(Release.App.Failure) -> Path::Path {
            try Release.App.path("\(machine.home.string)/Library/Developer/Xcode/Archives/\(build.day)/\(app.name) \(build.version).xcarchive")
        }

        func file(_ name: Swift.String, in folder: Path::Path) throws(Release.App.Failure) -> Path::Path {
            try Release.App.path("\(folder.string)/\(name)")
        }

        func facts() -> Release.App.Check.Facts {
            Release.App.Direct.Run.facts(app, repository: repository, on: machine)
        }

        static func facts(_ app: Release.App, repository: Path::Path, on machine: Release.App.Machine) -> Release.App.Check.Facts {
            let info = machine.bytes(repository / app.host / ("Info.plist" as Path::Path)).flatMap { Release.App.Info(bytes: $0.map(\.bitPattern)) }
            let settings = machine.project.settings(app, repository: repository, read: machine.text)
            let platform = machine.text(repository / ("Package.swift" as Path::Path)).flatMap(Release.App.Project.platform)
            let workspace = repository / app.workspace
            let workspaced =
                machine.exists(workspace / ("contents.xcworkspacedata" as Path::Path))
                ? machine.exists(workspace / ("xcshareddata/swiftpm/Package.resolved" as Path::Path))
                    ? "\(app.workspace) pins packages of its own, which the archive would build instead of Package.resolved's; delete xcshareddata/swiftpm/Package.resolved"
                    : nil
                : "\(app.workspace) is missing"
            var claims: Swift.String?
            do throws(Release.App.Claims.Unreadable) {
                _ = try Release.App.Claims(toml: machine.text(repository / app.claims) ?? "")
            } catch {
                claims = error.description
            }
            return .init(info: info, settings: settings, platform: platform, workspace: workspaced, claims: claims)
        }

        static func repository(_ repository: Path::Path, on machine: Release.App.Machine) -> [Release.App.Gate] {
            let branch = machine.run(["git", "branch", "--show-current"], in: repository).output
            let fetched = machine.succeeds(["git", "fetch", "-q", "origin", "main"], in: repository)
            let head = machine.run(["git", "rev-parse", "HEAD"], in: repository).output
            let remote = machine.run(["git", "rev-parse", "origin/main"], in: repository).output
            return [
                .init(name: "on main", failure: branch == "main\n" ? nil : "the branch is not main"),
                .init(name: "nothing uncommitted", failure: machine.cleanBesidesPins(repository) ? nil : "uncommitted changes"),
                .init(name: "main is pushed", failure: fetched && head == remote ? nil : "main is not origin/main"),
            ]
        }

        func notary() -> Swift.String? {
            guard let said = notarization.ready() else { return nil }
            guard !machine.screen.locked() else {
                return "the Mac's screen is locked, and the notary tool has failed behind it before: unlock the Mac and run this again. It says: \(said)"
            }
            return said
        }

        public func gates(for stage: Release.App.Stage) -> [Release.App.Gate] {
            var gates = Release.App.Check.all(app, facts()).map { Release.App.Gate(name: $0.rule.rawValue, failure: $0.failure) }
            gates += Self.repository(repository, on: machine)
            gates += Release.App.Certificate.gates(signing.identities(team: app.team), team: app.team, now: machine.now())
            gates.append(.init(name: "notary profile \(direct.notary)", failure: notary()))
            gates.append(.init(name: "update signing", failure: feed.ready()))
            gates += publisher.ready()
            gates.append(.init(name: clean, failure: machine.clean(site) ? nil : "\(site) is missing or dirty"))
            gates.append(.init(name: "the tap is clean", failure: cask.ready()))
            gates.append(.init(name: "acknowledgements are current", failure: app.acknowledged(repository: repository, on: machine, command: publisher.acknowledge).failure))
            switch stage {
            case .preparing:
                let released = machine.text(appcast)?.contains("<item>") ?? false
                let written = !(notes ?? "").allSatisfy(\.isWhitespace)
                gates.append(
                    .init(name: "release notes", failure: released && !written ? "a release after the first needs notes, which updaters read" : nil)
                )

            case .publishing:
                if shared { gates.append(unrelated()) }
                gates += publisher.sale()
            }
            return gates
        }
    }

    extension Release.App.Direct.Run {
        public func prepare() async throws(Release.App.Failure) {
            try machine.pin(repository)
            let gates = gates(for: .preparing)
            for warning in Release.App.Gate.warnings(gates) { machine.log(warning) }
            if let refusal = Release.App.Gate.refusal(gates) { throw refusal }
            try upgrade()

            machine.log("versioning \(build.version) (\(build.number))")
            let project = repository / app.settings
            let settings = machine.project.settings(app, repository: repository, read: machine.text)
            guard let versioned = build.versioned(project: try machine.read(project)), let minimum = settings?["MACOSX_DEPLOYMENT_TARGET"] else {
                throw .init("\(project) has no MARKETING_VERSION, CURRENT_PROJECT_VERSION or MACOSX_DEPLOYMENT_TARGET")
            }
            try machine.write(versioned, to: project)
            machine.log("testing")
            let proof = Release.App.Prover(app: app, repository: repository, machine: machine).prove()
            guard proof.failures.isEmpty else { throw .init("a public claim is not proven:\n" + proof.failures.joined(separator: "\n")) }
            guard proof.succeeded else { throw .init("swift test failed\n\(proof.said)") }
            for limit in proof.limits { machine.log("claim limit: \(limit)") }
            machine.log(Release.App.Claims.Proof.reach)
            try machine.commitRelease("\(app.name) \(build.version), released \(build.day)", in: repository)

            machine.log("archiving")
            defer { unregister() }
            machine.remove(out)
            try machine.create(out)
            let archived = try file("\(app.name).xcarchive", in: out)
            try archive.build(.init(workspace: repository / app.workspace, scheme: app.scheme, archive: archived))
            let export = out / ("export" as Path::Path)
            try archive.export(archived, as: .developerID, to: export)
            let bundle = try file("\(app.name).app", in: export)
            try add(command: bundle)
            try verify(bundle)
            let binary = try Release.App.path("\(bundle.string)/Contents/MacOS/\(app.name)")
            let architectures = try machine.execute(["lipo", "-archs", binary.string]).split(whereSeparator: \.isWhitespace).map(Swift.String.init)
            let requirements = Release.App.Requirements(minimum: minimum, architectures: architectures)

            machine.log("notarizing")
            let zip = try file(build.archive, in: out)
            try machine.execute(["ditto", "-c", "-k", "--keepParent", bundle.string, zip.string])
            try await notarization.notarize(zip)
            try await notarization.staple(bundle)
            machine.remove(zip)
            try machine.execute(["ditto", "-c", "-k", "--keepParent", bundle.string, zip.string])
            try signing.assess(bundle)
            try machine.copy(archived, to: try kept())
            try machine.execute(["git", "tag", build.tag], in: repository)

            machine.log("signing the update")
            let signature = try feed.signature(update: zip)
            try machine.create(downloads)
            try place(zip)
            guard let notices = app.acknowledged(repository: repository, on: machine).notices else {
                throw .init("the acknowledgements could not be gathered")
            }
            try machine.write(publisher.notices(notices), to: site / direct.site.notices)
            try machine.write(requirements.json + "\n", to: site / direct.site.requirements)
            try machine.write(try machine.read(repository / app.claims), to: site / direct.site.claims)
            let update = direct.site.download(app.name, build.version) + direct.site.updates
            let address: IETF.RFC.`3986`.URI
            do throws(IETF.RFC.`3986`.Error) {
                address = try IETF.RFC.`3986`.URI(update)
            } catch {
                throw .init("the update address \(update) is not a URI")
            }
            let item = Release.App.Feed.Item(
                name: app.name,
                version: build.version,
                build: build.number,
                date: machine.now(),
                minimum: minimum,
                notes: notes,
                url: address,
                signature: signature
            )
            try machine.write(try feed.offer(item, in: machine.text(appcast)), to: appcast)
            try feed.sign(feed: appcast)

            guard let bytes = machine.bytes(zip) else { throw .init("could not read \(zip)") }
            let digest = NIST.FIPS.`180`.SHA256.digest(bytes)
            guard let text = cask.render(.init(build: build, direct: direct, sha256: digest, requirements: requirements)) else {
                throw .init("the tap has no name for macOS \(minimum)")
            }
            try machine.write(text, to: try file("\(app.identifier).rb", in: out))
            try buildSite()
            machine.log("prepared \(app.name) \(build.version) (\(build.number)): notarized, in the appcast, cask written")
        }

        public func place(_ zip: Path::Path) throws(Release.App.Failure) {
            for name in [build.archive, "\(app.name)-latest.zip"] {
                try machine.copy(zip, to: try file(name, in: downloads))
            }
        }

        public func add(command bundle: Path::Path) throws(Release.App.Failure) {
            machine.log("adding the command \(direct.command)")
            try machine.execute(["swift", "build", "-c", "release", "--product", direct.command], in: repository)
            let products = Swift.String(try machine.execute(["swift", "build", "-c", "release", "--show-bin-path"], in: repository).trimming(where: \.isWhitespace))
            guard let identity = signing.identities(team: app.team).first(where: { $0.name == signing.read(bundle)?.authority }) else {
                throw .init("the exported app has no signing identity")
            }
            let command = bundle / direct.helper
            if let parent = command.parent { try machine.create(parent) }
            try machine.copy(try Release.App.path("\(products)/\(direct.command)"), to: command)
            try signing.sign(command, as: identity, keeping: .nothing)
            try signing.sign(bundle, as: identity, keeping: .bundle)
        }

        public func refusals(command bundle: Path::Path) -> [Swift.String] {
            let command = bundle / direct.helper
            guard machine.exists(command) else { return ["\(direct.helper) is missing"] }
            return build.refusals(signing.read(command)).map { "\(direct.helper): \($0)" }
        }

        func verify(_ bundle: Path::Path) throws(Release.App.Failure) {
            let info = machine.bytes(bundle / ("Contents/Info.plist" as Path::Path)).flatMap { Release.App.Info(bytes: $0.map(\.bitPattern)) }
            var refusals = build.refusals(signing.read(bundle), info: info)
            for (name, path, kind) in machine.walk(bundle) where kind == .file {
                guard let bytes = machine.bytes(path) else {
                    refusals.append("\(name) could not be read")
                    continue
                }
                for found in publisher.forbidden(in: bytes) { refusals.append("\(name) contains \(found)") }
            }
            refusals += self.refusals(command: bundle)
            guard refusals.isEmpty else { throw .init("the exported app must not ship:\n" + refusals.joined(separator: "\n")) }
        }

        public static let lsregister =
            "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

        public func unregister() {
            var folders = [out]
            do { folders.append(try kept()) } catch {}
            Release.App.Direct.Run.unregister(app, folders: folders, on: machine)
        }

        static func unregister(_ app: Release.App, folders: [Path::Path], on machine: Release.App.Machine) {
            var searched = folders
            if let derived = Path::Path(checking: "\(machine.home.string)/Library/Developer/Xcode/DerivedData") {
                for entry in machine.list(derived) where "\(entry.name)".hasPrefix("\(app.name)-") {
                    if let path = entry.validPath { searched.append(path / ("Build/Intermediates.noindex/ArchiveIntermediates" as Path::Path)) }
                }
            }
            for folder in searched {
                for (_, path, kind) in machine.walk(folder) where kind == .directory && path.string.hasSuffix(".app") {
                    _ = machine.run([lsregister, "-u", path.string])
                }
            }
        }

        public func upgrade() throws(Release.App.Failure) {
            guard let offered = machine.text(appcast), let previous = feed.previous(in: offered, except: build.version) else { return }
            machine.log("checking that \(previous.version) (\(previous.build)) is offered \(build.number)")
            let parent = try machine.scratch("upgrade")
            defer { machine.remove(parent) }
            let code = parent / ("code" as Path::Path)
            try machine.create(code)
            let tar = parent / ("code.tar" as Path::Path)
            try machine.execute(["git", "archive", "--format=tar", "-o", tar.string, "v\(previous.version)"], in: repository)
            try machine.execute(["tar", "-xf", tar.string, "-C", code.string])
            _ = machine.run(["cp", "-c", "-R", ".build", (code / (".build" as Path::Path)).string], in: repository)
            let tests = try file("Tests/\(app.name) Tests", in: code)
            let source = feed.upgrade(installed: previous.build, offered: [build.number] + feed.builds(in: offered, except: build.version))
            try machine.write(source, to: tests / ("Upgrade Path Tests.swift" as Path::Path))
            let result = machine.run(["swift", "test", "--filter", "Upgrade Path Tests"], in: code)
            guard result.succeeded else { throw .init("\(app.name) \(previous.version) would not be offered build \(build.number):\n\(result.tail)") }
        }

        func buildSite() throws(Release.App.Failure) {
            machine.log("building \(site)")
            try machine.execute(publisher.build, in: site)
        }

        func prepared() -> Swift.String {
            machine.text(repository / app.settings).flatMap(Release.App.Build.stated) ?? build.number
        }

        func offered() -> Swift.Bool {
            let live = machine.run(["curl", "-fsS", direct.site.live])
            return live.succeeded && live.output.contains("<sparkle:version>\(prepared())<")
        }
    }

    extension Release.App.Direct.Run {
        public func publish() throws(Release.App.Failure) {
            var later = ["main is pushed", clean]
            if shared { later.append("nothing uncommitted") }
            let gates = gates(for: .publishing).filter { !later.contains($0.name) }
            for warning in Release.App.Gate.warnings(gates) { machine.log(warning) }
            if let refusal = Release.App.Gate.refusal(gates) { throw refusal }
            try ship()
        }

        public func ship() throws(Release.App.Failure) {
            let prepared = try file("\(app.identifier).rb", in: out)
            guard let text = machine.text(prepared) else { throw .init("nothing prepared; prepare first") }
            guard try tagged() else { throw .init("HEAD is not the prepared \(build.tag); prepare first") }
            try buildSite()

            machine.log("pushing \(build.tag)")
            try machine.execute(["git", "push", "-q", "origin", "main", build.tag], in: repository)

            machine.log("publishing \(site)")
            if let page = direct.site.product {
                let product = site / page
                try machine.write(publisher.product(try machine.read(product), build), to: product)
            }
            for page in direct.site.pages {
                try machine.write(publisher.page(try machine.read(site / page)), to: site / page)
            }
            for path in direct.site.paths {
                try machine.execute(["git", "add", path.string], in: site)
            }
            try machine.commit("\(app.name) \(build.version)", in: site)
            try machine.execute(["git", "push", "-q"], in: site)
            if !offered() {
                try machine.execute(publisher.deploy, in: site)
                guard offered() else { throw .init("the live appcast lacks \(self.prepared())") }
            }

            machine.log("publishing the cask")
            try cask.publish(text, as: app.identifier)
            machine.log("published \(app.name) \(build.version)")
        }
    }
#endif
