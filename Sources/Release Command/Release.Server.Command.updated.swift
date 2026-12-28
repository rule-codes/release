#if Command
    import Environment
    import Git
    import Git_Client
    import Kernel_File
    import Package_Manager
    import Package_Manager_Model
    import Process

    extension Release.Server.Command {
        static let updated = "RELEASE_COMMAND_UPDATED"

        package static func package(of file: Path::Path) -> Path::Path? {
            file.parent?.parent?.parent
        }

        package static func revision(in resolved: Swift.String?) -> Git.Object.ID? {
            resolved.flatMap { Release.Server.Pin.pins(in: $0).first { $0.identity.underlying == "release" }?.revision }
        }

        package static func rebuilt(_ executable: Path::Path, in bin: Path::Path) -> Path::Path {
            guard let name = executable.lastComponent else { return executable }
            return bin.appending(name)
        }

        package static func current(built: Git.Object.ID?, head: Git.Object.ID?) -> Swift.Bool {
            guard let built, let head else { return false }
            return built == head
        }

        static func head(of resolved: Swift.String?) -> Git.Object.ID? {
            guard let resolved else { return nil }
            let file: Package.Resolved
            do { file = try Package.Resolved(parsing: resolved) } catch { return nil }
            guard let remote = file.pin(for: "release")?.location else { return nil }
            do throws(Release.Server.Cause) {
                let main = try Release.Server.Source.main()
                do throws(Git.Client.Error) { return try Git.Client().probe(remote, ref: main.branch).object } catch { return nil }
            } catch {
                return nil
            }
        }

        static func update(package: Path::Path, swift: Path::Path, home: Path::Path, program: Process.Program, log: Log) -> Int32? {
            guard Environment.read(updated) == nil else { return nil }
            let clock = _Concurrency.ContinuousClock()
            let began = clock.now
            func took(_ phase: Swift.String = "own update") -> Swift.String {
                "time: the release command's \(phase) took \(began.duration(to: clock.now).components.seconds) s"
            }
            let resolved = package / ("Package.resolved" as Path::Path)
            let text = read(resolved)
            let before = revision(in: text)
            if let before, current(built: before, head: head(of: text)) {
                log("the release command is built from main's head of rule-codes/release, \(Release.Server.abbreviated(before)); it does not update itself")
                log(took())
                return nil
            }
            let tools = Release.Server.Builder.environment(home: home)
            let caching = ["--cache-path", (home / Self.cache).string]
            func renew(_ only: [Swift.String]) -> Process.Output {
                Release.Server.Builder.update(
                    only: only,
                    caching: caching,
                    fetch: { program.run(tools + Release.Server.Builder.fetching($0), in: package).succeeded },
                    run: { program.run(tools + [swift.string] + $0, in: package) },
                    remove: { _ in },
                    say: { log($0) }
                )
            }
            let updating = renew(["release"])
            guard updating.succeeded else {
                log("the release command could not update itself; it runs as it was built:\n\(updating.said)")
                log(took())
                return nil
            }
            let after = revision(in: read(resolved))
            guard let after, after != before else {
                log(took())
                return nil
            }
            log("rule-codes/release moved from \(before.map(Release.Server.abbreviated) ?? "nothing") to \(Release.Server.abbreviated(after)); the release command builds itself again")
            guard let executable = CommandLine.arguments.first.flatMap({ Path::Path(checking: $0) }), let product = executable.lastComponent else {
                return closed(1, "error: the release command does not know its own program", log)
            }
            func build() -> Process.Output { program.run(tools + [swift.string, "build"] + caching + ["--product", "\(product)"], in: package) }
            let built = Self.built(
                build,
                renew: { _ = renew([]) },
                restore: {
                    guard let text else { return }
                    do throws(Release.Server.Cause) { try write(text, resolved) } catch { log("the pins of the release command were not put back:\n\(error.text)") }
                },
                say: { log($0) }
            )
            guard built.succeeded else {
                if built.signaled { return closed(1, "error: a signal ended the build of the release command", log) }
                log(took("own update, which failed,"))
                return nil
            }
            let shown = Swift.String(program.run(tools + [swift.string, "build"] + caching + ["--product", "\(product)", "--show-bin-path"], in: package).output.trimming(where: \.isWhitespace))
            guard let bin = Path::Path(checking: shown) else {
                return closed(1, "error: swift build names no folder of the rebuilt release command:\n\(shown)", log)
            }
            log(took("own update and build"))
            let continued = log.file.map { ["\(Log.continued)=\($0)"] } ?? []
            let ran = program.run(
                ["\(updated)=1"] + continued + [Self.rebuilt(executable, in: bin).string] + CommandLine.arguments.dropFirst(),
                in: package,
                streams: .inherit
            )
            return Self.code(ran.status)
        }

        package static func built(
            _ build: () -> Process.Output,
            renew: () -> Void,
            restore: () -> Void,
            say: (Swift.String) -> Void
        ) -> Process.Output {
            var built = build()
            if !built.succeeded, !built.signaled {
                say("the release command did not build with only rule-codes/release moved, so every package it uses moves:\n\(Release.Server.Builder.tail(built))")
                renew()
                built = build()
            }
            guard !built.succeeded else { return built }
            restore()
            say("WARNING: the release command did not build on the new rule-codes/release:\n\(Release.Server.Builder.tail(built))")
            if !built.signaled { say("it goes on as it was built before, without what is new in rule-codes/release") }
            return built
        }

        static func code(_ status: Process.Status) -> Int32 {
            switch status {
            case .exited(let code): code
            case .signaled(let signal), .stopped(let signal): 128 | signal & 0x7F
            }
        }
    }
#endif
