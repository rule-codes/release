#if Command
    import Environment
    import Kernel_File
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

        static func update(package: Path::Path, program: Release.Server.Program) {
            guard Environment.read(updated) == nil else { return }
            let resolved = package / ("Package.resolved" as Path::Path)
            let before = revision(in: read(resolved))
            let updating = program.run(["swift", "package", "update"], in: package)
            guard updating.succeeded else {
                print("the release command could not update itself; it runs as it was built:\n\(updating.said)")
                return
            }
            let after = revision(in: read(resolved))
            guard let after, after != before else { return }
            print("rule-codes/release moved from \(before.map(Release.Server.abbreviated) ?? "nothing") to \(Release.Server.abbreviated(after)); the release command builds itself again")
            guard let executable = CommandLine.arguments.first.flatMap({ try? Path::Path(validating: $0) }), let product = executable.lastComponent else {
                print("error: the release command does not know its own program")
                Process.Exit.normal(1)
            }
            let built = program.run(["swift", "build", "--product", "\(product)"], in: package)
            guard built.succeeded else {
                print("error: the release command did not build on the new rule-codes/release:\n\(Release.Server.Builder.tail(built))")
                Process.Exit.normal(1)
            }
            let shown = Release.Server.Check.trimmed(program.run(["swift", "build", "--product", "\(product)", "--show-bin-path"], in: package).output)
            guard let bin = try? Path::Path(validating: shown) else {
                print("error: swift build names no folder of the rebuilt release command:\n\(shown)")
                Process.Exit.normal(1)
            }
            let ran = program.run(
                ["\(updated)=1", Self.rebuilt(executable, in: bin).string] + CommandLine.arguments.dropFirst(),
                in: package,
                streams: .inherited
            )
            Process.Exit.normal(Self.code(ran.status))
        }

        static func code(_ status: Process.Status) -> Int32 {
            switch status {
            case .exited(let code): code
            case .signaled(let signal), .stopped(let signal): 128 + signal
            }
        }
    }
#endif
