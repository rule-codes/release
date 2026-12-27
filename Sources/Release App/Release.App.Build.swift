#if App
    extension Release.App {
        public struct Build: Sendable, Hashable {
            public let app: Release.App

            public let version: Version.Tools

            public let day: ISO.`8601`.`1`.CalendarDate

            public let features: ISO.`8601`.`1`.CalendarDate

            public let rebuild: Int

            public let number: Swift.String

            public init?(
                app: Release.App,
                version: Version.Tools,
                day: ISO.`8601`.`1`.CalendarDate,
                fixes: ISO.`8601`.`1`.CalendarDate? = nil,
                released: [Swift.String] = []
            ) {
                if let fixes, !(fixes < day) { return nil }
                let features = fixes ?? day
                let base = features == day ? day.basic : "\(features.basic).\(day.basic)"
                let counts = released.compactMap { build -> Int? in
                    if build == base { return 0 }
                    guard build.hasPrefix(base + ".") else { return nil }
                    return Self.count(build.dropFirst(base.count + 1))
                }
                let rebuild = counts.max().map { $0 &+ 1 } ?? 0
                self.app = app
                self.version = version
                self.day = day
                self.features = features
                self.rebuild = rebuild
                self.number = rebuild == 0 ? base : "\(base).\(rebuild)"
            }
        }
    }

    extension Release.App.Build {
        private static func count(_ text: Substring) -> Int? {
            guard text.utf8.count <= 7, text.first != "0", text.utf8.allSatisfy((0x30...0x39).contains) else { return nil }
            return Int(text)
        }

        public var tag: Swift.String { "v\(version)" }

        public var archive: Swift.String { "\(app.name)-\(version).zip" }

        public static func features(project: Swift.String) -> ISO.`8601`.`1`.CalendarDate? {
            Release.App.first(/"CURRENT_PROJECT_VERSION": "([0-9]{8})(\.[0-9]{8})?(\.[1-9][0-9]{0,6})?"/, in: project)
                .flatMap { ISO.`8601`.`1`.CalendarDate(basic: $0.output.1) }
        }

        public static func stated(project: Swift.String) -> Swift.String? {
            Release.App.first(/"CURRENT_PROJECT_VERSION": "([0-9]{8}(?:\.[0-9]{8})?(?:\.[1-9][0-9]{0,6})?)"/, in: project).map { Swift.String($0.output.1) }
        }

        public static func written(project: Swift.String) -> Swift.String? {
            Release.App.first(/"?CURRENT_PROJECT_VERSION"?\s*[:=]\s*"?([0-9.]+)/, in: project).map { Swift.String($0.output.1) }
        }

        public func versioned(project: Swift.String) -> Swift.String? {
            let marketing = /(?m)("?MARKETING_VERSION"?\s*[:=]\s*"?)[^";,\n]*/
            let current = /(?m)("?CURRENT_PROJECT_VERSION"?\s*[:=]\s*"?)[^";,\n]*/
            return Self.stating("\(version)", at: marketing, in: project).flatMap { Self.stating(number, at: current, in: $0) }
        }

        private static func stating(_ value: Swift.String, at setting: Regex<(Substring, Substring)>, in project: Swift.String) -> Swift.String? {
            guard Release.App.first(setting, in: project) != nil else { return nil }
            return project.replacing(setting) { "\($0.output.1)\(value)" }
        }

        public func refusals(_ signature: Release.App.Signing.Signature?, info: Release.App.Info?) -> [Swift.String] {
            var refusals = refusals(signature)
            let bundleVersion = info?["CFBundleVersion"]
            if bundleVersion != number { refusals.append("CFBundleVersion is \(bundleVersion ?? "missing"), not \(number)") }
            return refusals
        }

        public func refusals(_ signature: Release.App.Signing.Signature?) -> [Swift.String] {
            guard let signature else { return ["it is not signed"] }
            var refusals: [Swift.String] = []
            if signature.team != app.team { refusals.append("not signed by team \(app.team)") }
            if !signature.runtime { refusals.append("hardened runtime is off") }
            if !signature.timestamped { refusals.append("the signature has no secure timestamp") }
            if signature.entitlements.contains("com.apple.security.get-task-allow") {
                refusals.append("the app carries com.apple.security.get-task-allow")
            }
            return refusals
        }

        public func refusals(store info: Release.App.Info?) -> [Swift.String] {
            guard let info else { return ["its Info.plist could not be read"] }
            var refusals: [Swift.String] = []
            let identifier = info["CFBundleIdentifier"] ?? "missing"
            if identifier != app.bundle { refusals.append("CFBundleIdentifier is \(identifier), not \(app.bundle)") }
            let build = info["CFBundleVersion"] ?? "missing"
            if build != number { refusals.append("CFBundleVersion is \(build), not \(number)") }
            let version = info["CFBundleShortVersionString"] ?? "missing"
            if version != "\(self.version)" { refusals.append("CFBundleShortVersionString is \(version), not \(self.version)") }
            return refusals
        }
    }
#endif

#if App
    import Kernel_File
    extension Release.App.Build {
        public init(
            app: Release.App,
            version: Version.Tools,
            kind: Kind,
            repository: Path::Path,
            site: Path::Path?,
            feed: Release.App.Feed?,
            on machine: Release.App.Machine
        ) throws(Release.App.Failure) {
            guard let day = machine.today() else { throw .init("today could not be read from the clock") }
            let project = machine.text(repository / app.settings)
            var fixes: ISO.`8601`.`1`.CalendarDate?
            if kind == .fix {
                guard let features = project.flatMap(Self.features) else { throw .init("\(app.settings) states no build to fix") }
                fixes = features
            }
            let released: [Swift.String]
            if let direct = app.direct, let site, let feed {
                released = feed.builds(in: machine.text(site / direct.site.downloads / ("appcast.xml" as Path::Path)) ?? "", except: version)
            } else {
                released = project.flatMap(Self.written).map { [$0] } ?? []
            }
            guard let build = Self(app: app, version: version, day: day, fixes: fixes, released: released) else {
                throw .init("a fix must fix features released before today")
            }
            self = build
        }
    }
#endif
