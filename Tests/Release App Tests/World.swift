#if App
    import File_System
    import File_System_Interface
    import Kernel_File
    import Process
    import Process_Interface
    import Release_App
    import Synchronization

    final class World: Sendable {
        struct State: Sendable {
            var commands: [[Swift.String]] = []
            var journal: [Swift.String] = []
            var feed: Swift.String?
            var tap: Swift.String?
            var locked = false
            var notary: Swift.String?
            var answers: [Swift.String: Swift.String] = [:]
            var failing: Set<Swift.String> = []
            var published: [Swift.String] = []
            var now = Time.Instant(secondsSinceUnixEpoch: 1_793_577_600)
            var sealed: Swift.String?
        }

        // SAFETY: a Mutex, not an actor: these fields change together in one step with no await inside; no atomic holds them.
        let state: Mutex<State>

        let root: Path::Path

        init(_ change: (inout State) -> Void = { _ in }) {
            var state = State()
            change(&state)
            self.state = Mutex(state)
            let name = "/tmp/release-app-tests-\(UInt64.random(in: 0...UInt64.max))"
            do throws(Path::Path.Error) { self.root = try Path::Path(validating: name) } catch { fatalError("\(error)") }
        }

        deinit {
            do { try File.System.Writing.system.delete(at: root, contents: .deleted) } catch {}
        }

        var repository: Path::Path { root / ("repository" as Path::Path) }

        var site: Path::Path { root / ("site" as Path::Path) }

        func write(_ text: Swift.String, _ path: Path::Path) {
            do throws(File.System.Write.Atomic.Error) {
                try File.System.Writing.system.write(Array(text.utf8).map(Byte.init(bitPattern:)), to: path, intermediates: .created, options: .init())
            } catch { fatalError("\(error)") }
        }

        var commands: [[Swift.String]] { state.withLock { $0.commands } }

        var running: Process.Running {
            Process.Running { input in
                let arguments = Array(input.configuration.arguments.dropFirst())
                self.note("run \(arguments.joined(separator: " "))" + (input.configuration.directory.map { " in \($0)" } ?? ""))
                return self.state.withLock { state in
                    state.commands.append(arguments)
                    let line = arguments.joined(separator: " ")
                    let failed = state.failing.contains { line.hasPrefix($0) }
                    let output = state.answers.filter { line.hasPrefix($0.key) }.max { $0.key.count < $1.key.count }?.value ?? ""
                    return Process.Output(status: .exited(code: failed ? 1 : 0), stdout: Array(output.utf8), stderr: [])
                }
            }
        }

        func note(_ line: Swift.String) {
            state.withLock { $0.journal.append(line.replacing(root.string, with: "~")) }
        }

        private func opened(_ path: Path::Path) -> Path::Path {
            let sealed = state.withLock { $0.sealed }
            return sealed.map(path.string.hasSuffix) == true ? "/nonexistent/release-app-tests" : path
        }

        var reading: File.System.Reading {
            File.System.Reading(
                exists: { input in File.System.Reading.system.exists(at: input.path) },
                info: { input throws(Kernel.File.Stats.Error) in try File.System.Reading.system.info(at: input.path, links: input.links) },
                bytes: { input throws(File.System.Read.Full.Error) in try File.System.Reading.system.bytes(at: self.opened(input.path)) },
                list: { input throws(File.Directory.Contents.Error) in try File.System.Reading.system.list(at: input.directory) }
            )
        }

        var writing: File.System.Writing {
            let system = File.System.Writing.system
            return File.System.Writing(
                write: { input throws(File.System.Write.Atomic.Error) in
                    self.note("write \(input.path)")
                    try system.write(input.bytes, to: input.path, intermediates: input.intermediates, options: input.options)
                },
                delete: { input throws(File.System.Delete.Error) in
                    self.note("delete \(input.path)")
                    try system.delete(at: self.opened(input.path), contents: input.contents)
                },
                copy: { input throws(File.System.Copy.Error) in try system.copy(from: input.source, to: input.destination, options: input.options) },
                move: { input throws(File.System.Move.Error) in try system.move(from: input.source, to: input.destination, options: input.options) }
            )
        }

        var machine: Release.App.Machine {
            .init(
                running: running,
                path: ["/usr/bin"],
                reading: reading,
                writing: writing,
                project: .init(settings: { _ in nil }, products: { _ in nil }),
                screen: .init(locked: { _ in self.state.withLock { $0.locked } }),
                home: root / ("home" as Path::Path),
                temporary: root / ("temporary" as Path::Path),
                now: { self.state.withLock { $0.now } },
                log: { _ in }
            )
        }

        func run(of app: Release.App = .example, site: Path::Path? = nil, notes: Swift.String? = nil) -> Release.App.Direct.Run {
            guard let build = Release.App.Build.of(app) else { fatalError("no build") }
            let run = Release.App.Direct.Run(
                build: build,
                repository: repository,
                tap: "example/tap",
                publisher: .init(site: site ?? self.site, forbidden: [], build: ["make"], deploy: ["deploy"], acknowledge: "acknowledge", product: { page, _ in page }),
                notes: notes,
                machine: machine,
                signing: .init(identities: { _ in [] }, sign: { _ in }, read: { _ in nil }, assess: { _ in }),
                notarization: .init(ready: { _ in self.state.withLock { $0.notary } }, notarize: { _ in }, staple: { _ in }),
                archive: .init(build: { _ in }, export: { _ in }),
                feed: .init(
                    ready: { _ in nil },
                    builds: { _ in [] },
                    previous: { _ in nil },
                    offer: { input in input.feed ?? "" },
                    signature: { _ in "" },
                    sign: { _ in },
                    upgrade: { _ in "" }
                ),
                cask: .init(ready: { _ in nil }, render: { _ in "cask" }, publish: { input in self.state.withLock { $0.published.append(input.cask) } })
            )
            guard let run else { fatalError("no run") }
            return run
        }
    }
#endif
