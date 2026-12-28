#if App
    import File_System
    import File_System_Interface
    import Process
    import Process_Interface
    import Release_App
    import Synchronization
    import Testing

    final class Rehearsal: Sendable {
        static let key = "7JL5My8Y4CjcUcBWyalA5OdH92bUbTCwg3AGGkll/44="

        struct State: Sendable {
            var logged: [Swift.String] = []
            var asked = 0
            var signed: [Swift.String] = []
            var uploaded: [Release.App.Store.Platform] = []
            var settings = Rehearsal.settings
            var signature: Release.App.Signing.Signature? = .good
            var symbol = "pass"
            var live = true
            var shipped = "app"
            var upload: Swift.String?
            var cask: Swift.String? = "cask"
            var changes: [Swift.String: [(path: Swift.String, text: Swift.String?)]] = [:]
            var manifests: [Swift.String: Swift.String] = [:]
        }

        static let settings = [
            "DEVELOPMENT_TEAM": "TEAM000000",
            "ENABLE_APP_SANDBOX": "NO",
            "ENABLE_HARDENED_RUNTIME": "YES",
            "MACOSX_DEPLOYMENT_TARGET": "15.0",
            "MARKETING_VERSION": "0.9",
            "CURRENT_PROJECT_VERSION": "20261001",
        ]

        // SAFETY: a Mutex, not an actor: the tools are synchronous closures, and none awaits while it holds these fields.
        let state: Mutex<State>

        let world: World

        let app: Release.App

        init(_ app: Release.App = .proven, _ change: (inout State) -> Void = { _ in }, world: (inout World.State) -> Void = { _ in }) throws {
            var state = State()
            state.settings["PRODUCT_BUNDLE_IDENTIFIER"] = app.bundle
            change(&state)
            self.state = Mutex(state)
            self.app = app
            self.world = World {
                $0.answers["git branch --show-current"] = "main\n"
                $0.answers["git rev-parse"] = "0123456\n"
                $0.answers["git tag --points-at HEAD"] = "v1.0\n"
                $0.answers["lipo -archs"] = "arm64 x86_64\n"
                $0.failing = ["git diff --cached --quiet"]
                world(&$0)
            }
            write("Hosts/\(app.name)/Info.plist", Self.info(["SUFeedURL": "https://example.com/example/appcast.xml", "SUPublicEDKey": Self.key], flags: true))
            write("\(app.name).xcworkspace/contents.xcworkspacedata", "")
            write(
                "\(app.settings)",
                "\(app.settings)".hasSuffix(".xcconfig")
                    ? state.settings.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)\n" }.joined()
                    : #"{"MARKETING_VERSION": "0.9", "CURRENT_PROJECT_VERSION": "20261001"}"#
            )
            write("claims.toml", Self.claims)
            write("Package.swift", "platforms: [.macOS(.v15)]")
            write("Package.resolved", Self.pins)
            self.state.withLock { state in
                state.manifests["repository"] = state.manifests["repository"] ?? Self.manifest(of: Self.products)
                for (name, module) in [("thing", "Thing"), ("own", "Own"), ("open", "Open")] {
                    state.manifests[name] = Self.manifest(of: module)
                }
            }
            write(".build/checkouts/thing/LICENSE.txt", "Permission is hereby granted, free of charge, to everyone.\r\n")
            write(".build/checkouts/thing/NOTICE", "The notice of thing.\n")
        }

        static let pins = #"""
            {"originHash":"x","pins":[
            {"identity":"thing","kind":"remoteSourceControl","location":"https://example.com/thing.git","state":{"revision":"0123456789012345678901234567890123456789","version":"1.0.0"}},
            {"identity":"own","kind":"remoteSourceControl","location":"https://example.com/own","state":{"revision":"0123456789012345678901234567890123456789","version":"1.0.0"}},
            {"identity":"open","kind":"remoteSourceControl","location":"https://example.com/open","state":{"revision":"0123456789012345678901234567890123456789","version":"1.0.0"}}
            ],"version":3}
            """#

        static let claims = """
            [[claim]]
            id = "names-it"
            says = "Names it"
            tests = ["Report Tests/names it"]
            limit = "only on a Mac"

            """

        static let products = [("Example Core", #""library":["automatic"]"#), ("example", #""executable":null"#)]

        static func manifest(of module: Swift.String) -> Swift.String {
            """
            {"name":"\(module)","toolsVersion":{"_version":"6.0.0"},"dependencies":[],
            "products":[{"name":"\(module)","settings":[],"targets":["\(module)"],"type":{"library":["automatic"]}}],
            "targets":[{"name":"\(module)","dependencies":[],"exclude":[],"packageAccess":true,"resources":[],"settings":[],"type":"regular"}]}
            """
        }

        static func manifest(of products: [(name: Swift.String, type: Swift.String)]) -> Swift.String {
            let listed = products.map { #"{"name":"\#($0.name)","settings":[],"targets":["\#($0.name)"],"type":{\#($0.type)}}"# }.joined(separator: ",")
            let dependencies = ["thing.git", "own", "open"].map { name in
                #"""
                {"sourceControl":[{"identity":"\#(name.prefix { $0 != "." })","location":{"remote":[{"urlString":"https://example.com/\#(name)"}]},
                "productFilter":null,"requirement":{"range":[{"lowerBound":"1.0.0","upperBound":"2.0.0"}]},"traits":[{"name":"default"}]}]}
                """#
            }
            let linked = [("Thing", "thing"), ("Own", "own"), ("Open", "open")].map { #"{"product":["\#($0)","\#($1)",null,null]}"# }
            return #"""
                {"name":"example-app","toolsVersion":{"_version":"6.0.0"},"dependencies":[\#(dependencies.joined(separator: ","))],
                "products":[\#(listed)],"targets":[
                {"name":"Example Core","dependencies":[\#(linked.joined(separator: ","))],"exclude":[],"packageAccess":true,"resources":[],"settings":[],"type":"regular"},
                {"name":"example","dependencies":[{"byName":["Example Core",null]}],"exclude":[],"packageAccess":true,"resources":[],"settings":[],"type":"executable"}]}
                """#
        }

        static func info(_ strings: [Swift.String: Swift.String], flags: Bool = false) -> Swift.String {
            let entries = strings.sorted { $0.key < $1.key }.map { "<key>\($0.key)</key><string>\($0.value)</string>" }.joined()
            let set = flags ? "<key>SURequireSignedFeed</key><true/><key>SUVerifyUpdateBeforeExtraction</key><true/>" : ""
            return #"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>\#(entries)\#(set)</dict></plist>"#
        }

        func dropPins() throws {
            try File.System.Writing.system.delete(at: world.repository / ("Package.resolved" as Path::Path), contents: .deleted)
        }

        func expectPinned() throws {
            let update = try #require(commands.firstIndex(of: "swift package update"))
            let added = try #require(commands.firstIndex(of: "git add --force Package.resolved"))
            let commit = try #require(commands.firstIndex { $0.hasPrefix("git commit -qam") })
            #expect(update < added)
            #expect(logged.contains("pinning every dependency to its latest"))
            #expect(added < commit)
        }

        func write(_ relative: Swift.String, _ text: Swift.String) { world.write(text, path("\(world.repository)/\(relative)")) }

        func path(_ text: Swift.String) -> Path::Path {
            do throws(Release.App.Failure) { return try Release.App.path(text) } catch { fatalError("\(error)") }
        }

        func text(_ path: Path::Path) -> Swift.String? {
            do { return Swift.String(decoding: try File.System.Reading.system.bytes(at: path).map(\.bitPattern), as: UTF8.self) } catch { return nil }
        }

        var logged: [Swift.String] { state.withLock { $0.logged } }

        func journal(from start: Swift.String) -> [Swift.String] {
            Array(world.state.withLock { $0.journal }.drop { !$0.hasPrefix(start) })
        }

        var commands: [Swift.String] { world.commands.map { $0.joined(separator: " ") } }

        private func shell(_ arguments: [Swift.String]) {
            _ = Process.Program(running: .spawn, path: ["/usr/bin", "/bin"]).run(arguments)
        }

        private func act(_ arguments: [Swift.String], in directory: Path::Path?) -> Swift.String? {
            let last = arguments.last ?? ""
            let line = arguments.joined(separator: " ")
            for change in state.withLock({ state in state.changes.filter { line.hasPrefix($0.key) }.flatMap(\.value) }) {
                let place = path("\(world.root)/\(change.path)")
                if let text = change.text { world.write(text, place) } else { shell(["rm", "-rf", place.string]) }
            }
            switch arguments.first {
            case "mkdir": shell(arguments)
            case "ditto" where arguments.contains("-c"): world.write("zip", path(last))

            case "ditto":
                shell(["mkdir", "-p", arguments[2].split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")])
                shell(["cp", "-R", arguments[1], arguments[2]])

            case "swift" where arguments == ["swift", "package", "update"]: write("Package.resolved", Self.pins)
            case "swift" where arguments.contains("--show-bin-path"): return "\(world.root)/bin\n"
            case "swift" where arguments.contains("--product"): world.write("command", path("\(world.root)/bin/example"))

            case "swift" where arguments.contains("--event-stream-output-path"):
                let symbol = state.withLock { $0.symbol }
                let events = symbol.isEmpty ? "" : `Release.App.Claims Tests`.events([("Report Tests", "names it", symbol)])
                world.write(last.contains("proof-") ? "" : events, path(last))

            case "package" where last == "dump-package":
                let folder = directory?.string.split(separator: "/").last.map(Swift.String.init) ?? ""
                return state.withLock { $0.manifests[folder] }

            case "curl":
                let live = state.withLock { state in
                    state.asked += 1
                    return state.live && state.asked > 1
                }
                return live ? "<sparkle:version>20261101</sparkle:version><sparkle:version>20261102<" : "<rss/>"

            default: break
            }
            return nil
        }

        var machine: Release.App.Machine {
            let answered = world.running
            return .init(
                running: Process.Running { input throws(Process.Error) in
                    let arguments = Array(input.configuration.arguments.dropFirst())
                    let output = try answered(input.configuration)
                    guard let text = self.act(arguments, in: input.configuration.directory) else { return output }
                    return Process.Output(status: output.status, stdout: Array(text.utf8), stderr: [])
                },
                path: ["/usr/bin"],
                reading: world.reading,
                writing: world.writing,
                project: .init(settings: { _ in self.state.withLock { $0.settings } }, products: { _ in ["Example Core"] }),
                screen: .unlocked,
                home: world.root / ("home" as Path::Path),
                temporary: world.root / ("temporary" as Path::Path),
                now: world.machine.now,
                log: { line in
                    self.world.note("say \(line)")
                    self.state.withLock { $0.logged.append(line) }
                }
            )
        }

        var signing: Release.App.Signing {
            .init(
                identities: { _ in
                    [.init(name: "Developer ID Application: Example (TEAM000000)", team: "TEAM000000", expiry: Time.Instant(secondsSinceUnixEpoch: 1_900_000_000))]
                },
                sign: { input in
                    self.world.note("sign \(input.path) keeping \(input.keeping)")
                    self.state.withLock { $0.signed.append(input.path.string) }
                },
                read: { _ in self.state.withLock { $0.signature } },
                assess: { input in self.world.note("assess \(input.app)") }
            )
        }

        func archive(_ build: Release.App.Build) -> Release.App.Archive {
            let numbers = ["CFBundleIdentifier": app.bundle, "CFBundleVersion": build.number, "CFBundleShortVersionString": "\(build.version)"]
            return .init(
                build: { input in
                    let request = input.request
                    self.world.note(
                        "archive \(request.workspace) \(request.scheme) \(request.platform?.rawValue ?? "-") \(request.team ?? "-") \(request.derived?.string ?? "-") to \(request.archive)"
                    )
                    let products = "\(input.request.archive)/Products/Applications/\(self.app.name).app"
                    let place = input.request.platform?.info ?? "Contents/Info.plist"
                    self.world.write(Self.info(numbers), self.path("\(products)/\(place)"))
                },
                export: { input in
                    self.world.note("export \(input.archive) as \(input.method) to \(input.folder)")
                    let bundle = "\(input.folder)/\(self.app.name).app"
                    self.world.write(Self.info(numbers), self.path("\(bundle)/Contents/Info.plist"))
                    self.world.write(self.state.withLock { $0.shipped }, self.path("\(bundle)/Contents/MacOS/\(self.app.name)"))
                }
            )
        }

        var feed: Release.App.Feed {
            .init(
                ready: { _ in self.world.state.withLock { $0.feed } },
                builds: { _ in ["20261001"] },
                previous: { _ in .init(version: .v("0.9"), build: "20261001") },
                offer: { input in (input.feed ?? "") + "<item>\(input.item.version) \(input.item.url) \(input.item.signature)</item>" },
                signature: { input in
                    self.world.note("sign the update \(input.update)")
                    return "signature"
                },
                sign: { input in self.world.note("sign the feed \(input.feed)") },
                upgrade: { input in "// from \(input.installed) to \(input.offered.joined(separator: ", "))" }
            )
        }

        var build: Release.App.Build {
            get throws {
                try .init(app: app, version: .v("1.0"), kind: .feature, repository: world.repository, site: world.site, feed: feed, on: machine)
            }
        }

        func direct(notes: Swift.String? = "<p>Fixed</p>", forbidden: [Swift.String] = [], site: Path::Path? = nil) throws -> Release.App.Direct.Run {
            let site = site ?? world.site
            world.write("the product", site / ("Sources/Example.md" as Path::Path))
            world.write("the index", site / ("Sources/index.md" as Path::Path))
            let build = try build
            let notices = try app.acknowledgements(repository: world.repository, on: machine)
            write("Hosts/Example/Example/Acknowledgements.txt", notices.text)
            return try #require(
                Release.App.Direct.Run(
                    build: build,
                    repository: world.repository,
                    tap: "example/tap",
                    publisher: .init(
                        site: site,
                        forbidden: forbidden,
                        build: ["make"],
                        deploy: ["deploy"],
                        acknowledge: "acknowledge",
                        product: { page, build in "\(page) \(build.version)" }
                    ),
                    notes: notes,
                    machine: machine,
                    signing: signing,
                    notarization: .init(
                        ready: { _ in nil },
                        notarize: { input in self.world.note("notarize \(input.archive)") },
                        staple: { input in self.world.note("staple \(input.app)") }
                    ),
                    archive: archive(build),
                    feed: feed,
                    cask: .init(
                        ready: { _ in self.world.state.withLock { $0.tap } },
                        render: { input in self.state.withLock { $0.cask }.map { _ in "\(input.entry.build.version) \(input.entry.requirements.minimum)" } },
                        publish: { input in
                            self.world.note("publish the cask \(input.identifier)")
                            self.world.state.withLock { $0.published.append(input.cask) }
                        }
                    )
                )
            )
        }

        func store() throws -> Release.App.Store.Run {
            let build = try build
            return try #require(
                Release.App.Store.Run(
                    build: build,
                    repository: world.repository,
                    machine: machine,
                    signing: signing,
                    archive: archive(build),
                    upload: .init(
                        ready: { _ in self.state.withLock { $0.upload } },
                        send: { input in
                            self.world.note("upload \(input.archive) for \(input.platform)")
                            self.state.withLock { $0.uploaded.append(input.platform) }
                        }
                    )
                )
            )
        }
    }

    extension Release.App {
        static let proven = proven(settings: "Hosts/Example/Example.xcodeproj/project.xcproj")

        static func proven(settings: Path::Path) -> Release.App {
            Release.App(
                identifier: "example",
                name: "Example",
                team: "TEAM000000",
                distribution: .direct(.example),
                bundle: "com.example.app",
                summary: "An example.",
                unlicensed: ["own": .own, "open": .pending("asked for on 1 May")],
                host: "Hosts/Example",
                workspace: "Example.xcworkspace",
                scheme: "Example",
                settings: settings,
                proofs: ["thing"]
            )
        }
    }
#endif
