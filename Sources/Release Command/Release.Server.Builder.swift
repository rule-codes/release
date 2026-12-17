#if Command
    import File_System
    import File_System_Interface
    import Kernel_File
    import Path

    extension Release.Server.Builder {
        static func swift(
            _ server: Release.Server,
            // swift-linter:disable:next raw concept
            // REASON: folders and an executable on this machine, handed to the programs as written.
            package: Swift.String,
            home: Swift.String,
            swift: Swift.String,
            testing: [Swift.String],
            program: Release.Server.Program,
            writing: File.System.Writing = .system
        ) -> Self {
            let fixed = ["env", "-i", "HOME=\(home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"]
            let toolchain = server.toolchain
            let release = Self.release(toolchain)
            @Sendable func run(_ arguments: [Swift.String]) -> Release.Server.Program.Output { program.run(fixed + [swift] + arguments, in: package) }
            @Sendable func remove(_ relative: Swift.String) {
                guard let target = try? File.Path(validating: package + "/" + relative) else { return }
                try? writing.delete(at: target, contents: .deleted)
            }
            return Self(
                resolve: { input throws(Release.Server.Cause) in
                    if !input.only.isEmpty {
                        let restored = program.run(fixed + ["git", "checkout", "--", "Package.resolved"], in: package)
                        guard restored.succeeded else { throw restored.cause }
                    }
                    var updated = run(["package", "update"] + input.only)
                    if !updated.succeeded, input.only.isEmpty {
                        for stale in [".build/workspace-state.json", ".build/checkouts", "Package.resolved"] { remove(stale) }
                        updated = run(["package", "update"])
                    }
                    guard updated.succeeded else { throw .init(Self.tail(updated)) }
                    let text =
                        (try? File.System.Reading.system.bytes(at: File.Path(validating: package + "/Package.resolved")))
                        .map { Swift.String(decoding: $0.map(\.bitPattern), as: UTF8.self) } ?? ""
                    return Release.Server.Pin.pins(in: text)
                },
                fresh: { input in
                    let since = "--since=\(input.hours).hours"
                    let found = program.run(fixed + ["git", "log", "-1", since, "--fixed-strings", "--grep=\(input.subject)", "--format=%h"], in: package)
                    return found.succeeded && !Release.Server.Check.trimmed(found.output).isEmpty
                },
                build: { _ throws(Release.Server.Cause) in
                    if !run(["sdk", "list"]).output.split(separator: "\n").contains(Substring(toolchain.sdk)) {
                        let installed = run(["sdk", "install", toolchain.bundle, "--checksum", toolchain.checksum])
                        guard installed.succeeded else { throw installed.cause }
                    }
                    let built = run(release + ["--product", server.product, "--force-resolved-versions"])
                    guard built.succeeded else { throw .init(Self.tail(built)) }
                    let bin = Release.Server.Check.trimmed(run(release + ["--show-bin-path"]).output)
                    let configured = run(["sdk", "configure", "--show-configuration", toolchain.sdk, toolchain.triple])
                    guard let root = Self.root(configured.output) else { throw .init("the SDK \(toolchain.sdk) names no root:\n\(configured.said)") }
                    let image = package + "/.build/image"
                    remove(".build/image")
                    do {
                        try writing.write([], to: try File.Path(validating: image + "/.made"), intermediates: .created, options: .init())
                        try writing.copy(
                            from: try File.Path(validating: root + "/usr/libexec/swift/linux-static/" + Release.Server.backtracer),
                            to: try File.Path(validating: image + "/" + Release.Server.backtracer),
                            options: .init()
                        )
                    } catch {
                        throw .init("the image's build context \(image) was not made: \(error)")
                    }
                    let stripped = program.run([Self.objcopy(beside: swift), "--strip-debug", "\(bin)/\(server.product)", "\(image)/\(server.product)"], in: package)
                    guard stripped.succeeded else { throw stripped.cause }
                },
                test: { _ throws(Release.Server.Cause) in
                    let tested = program.run(fixed + testing + [swift, "test", "--force-resolved-versions"], in: package)
                    guard tested.succeeded else { throw .init(Self.tail(tested)) }
                    return Self.summary(tested)
                }
            )
        }

        static func root(_ configuration: Swift.String) -> Swift.String? {
            let prefix = "sdkRootPath: "
            return configuration.split(separator: "\n").first { $0.hasPrefix(prefix) }.map { Release.Server.Check.trimmed(Swift.String($0.dropFirst(prefix.count))) }
        }

        static func objcopy(beside swift: Swift.String) -> Swift.String {
            guard let slash = swift.lastIndex(of: "/") else { return "llvm-objcopy" }
            return swift[...slash] + "llvm-objcopy"
        }

        static func summary(_ output: Release.Server.Program.Output) -> [Swift.String] {
            (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
                .filter { $0.contains("skipped") || $0.contains("Test run with") || $0.hasPrefix("Executed ") }
                .map { Release.Server.Check.trimmed(Swift.String($0)) }
        }

        package static func release(_ toolchain: Release.Server.Toolchain) -> [Swift.String] {
            ["build", "-c", "release", "--swift-sdk", toolchain.sdk, "--triple", toolchain.triple]
        }

        static func tail(_ output: Release.Server.Program.Output) -> Swift.String {
            let lines = (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
            var seen = Swift.Set<Substring>()
            let errors = lines.filter { ($0.contains("error:") || $0.hasPrefix("✘") || $0.contains(" recorded an issue ") || $0.contains(" failed after ")) && seen.insert($0).inserted }.prefix(40)
            let last = lines.suffix(20).filter { !seen.contains($0) }
            let status =
                output.status == 137
                ? "exit status 137: the process was killed, most often because it ran out of memory"
                : "exit status \(output.status)"
            return (errors + last + [Substring(status)]).joined(separator: "\n")
        }
    }
#endif
