#if Command
    import Environment
    import Process

    extension Release.Server.Command {
        static let updated = "RELEASE_COMMAND_UPDATED"

        // swift-linter:disable:next raw concept
        // REASON: the source path the compiler gives as #filePath, a folder on this machine handed to swift as written.
        package static func package(of file: Swift.String) -> Swift.String {
            var parts = file.split(separator: "/", omittingEmptySubsequences: false)
            parts.removeLast(Swift.min(3, parts.count))
            return parts.joined(separator: "/")
        }

        package static func revision(in resolved: Swift.String?) -> Swift.String? {
            resolved.flatMap { Release.Server.Pin.pins(in: $0).first { $0.identity == "release" }?.revision }
        }

        // swift-linter:disable:next raw concept
        // REASON: the program path swift run gives as the first argument and the folder swift build names, both handed to a process as written.
        package static func rebuilt(_ executable: Swift.String, in bin: Swift.String) -> Swift.String {
            bin + "/" + (executable.split(separator: "/").last.map(Swift.String.init) ?? executable)
        }

        static func update(package: Swift.String, program: Release.Server.Program) {
            guard Environment.read(updated) == nil, !package.isEmpty else { return }
            let before = revision(in: read(package + "/Package.resolved"))
            let resolved = program.run(["swift", "package", "update"], in: package)
            guard resolved.succeeded else {
                print("the release command could not update itself; it runs as it was built:\n\(resolved.said)")
                return
            }
            let after = revision(in: read(package + "/Package.resolved"))
            guard let after, after != before else { return }
            print("rule-codes/release moved from \(before.map { Swift.String($0.prefix(7)) } ?? "nothing") to \(after.prefix(7)); the release command builds itself again")
            let executable = CommandLine.arguments.first ?? ""
            let product = executable.split(separator: "/").last.map(Swift.String.init) ?? ""
            let built = program.run(["swift", "build", "--product", product], in: package)
            guard built.succeeded else {
                print("error: the release command did not build on the new rule-codes/release:\n\(Release.Server.Builder.tail(built))")
                Process.Exit.normal(1)
            }
            let bin = Release.Server.Check.trimmed(program.run(["swift", "build", "--product", product, "--show-bin-path"], in: package).output)
            let ran = program.run(
                ["\(updated)=1", Self.rebuilt(executable, in: bin)] + CommandLine.arguments.dropFirst(),
                in: package,
                streamed: true
            )
            Process.Exit.normal(ran.status)
        }
    }
#endif
