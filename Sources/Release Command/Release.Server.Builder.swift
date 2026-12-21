#if Command
    import File_System
    import File_System_Interface
    import Kernel_File
    import Path

    extension Release.Server.Builder {
        static func swift(
            _ server: Release.Server,
            package: Path::Path,
            home: Path::Path,
            swift: Path::Path,
            testing: [Environment.Name: Swift.String],
            program: Release.Program,
            log: @escaping @Sendable (Swift.String) -> Void = { _ in },
            writing: File.System.Writing = .system
        ) -> Self {
            let fixed = ["env", "-i", "HOME=\(home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"]
            let toolchain = server.toolchain
            let release = Self.release(toolchain)
            @Sendable func run(_ arguments: [Swift.String]) -> Release.Program.Output { program.run(fixed + [swift.string] + arguments, in: package) }
            @Sendable func remove(_ relative: Path::Path) {
                do {
                    try writing.delete(at: package / relative, contents: .deleted)
                } catch {}
            }
            return Self(
                resolve: { input throws(Release.Server.Cause) in
                    if !input.only.isEmpty {
                        let restored = program.run(fixed + ["git", "checkout", "--", "Package.resolved"], in: package)
                        guard restored.succeeded else { throw restored.cause }
                    }
                    let updated = Self.update(
                        only: input.only.map(\.underlying),
                        run: run,
                        remove: remove,
                        wait: { _ = program.run(fixed + ["sleep", "\($0)"], in: package) },
                        say: log
                    )
                    guard updated.succeeded else { throw .init(Self.tail(updated)) }
                    var text = ""
                    do {
                        let bytes = try File.System.Reading.system.bytes(at: package / ("Package.resolved" as Path::Path))
                        text = Swift.String(decoding: bytes.map(\.bitPattern), as: UTF8.self)
                    } catch {}
                    return Release.Server.Pin.pins(in: text)
                },
                fresh: { input in
                    let since = "--since=\(input.span.components.seconds / 3600).hours"
                    let found = program.run(fixed + ["git", "log", "-1", since, "--fixed-strings", "--grep=\(input.subject)", "--format=%h"], in: package)
                    return found.succeeded && !Release.trimmed(found.output).isEmpty
                },
                build: { _ throws(Release.Server.Cause) in
                    if !run(["sdk", "list"]).output.split(separator: "\n").contains(Substring("\(toolchain.sdk)")) {
                        let installed = run(["sdk", "install", "\(toolchain.bundle)", "--checksum", toolchain.checksum.hex])
                        guard installed.succeeded else { throw installed.cause }
                    }
                    let built = run(release + ["--product", server.product.underlying, "--force-resolved-versions"])
                    guard built.succeeded else { throw .init(Self.tail(built)) }
                    let shown = Release.trimmed(run(release + ["--show-bin-path"]).output)
                    guard let bin = Path::Path(checking: shown) else { throw .init("swift build names no folder of its products:\n\(shown)") }
                    let configured = run(["sdk", "configure", "--show-configuration", "\(toolchain.sdk)", "\(toolchain.triple)"])
                    guard let root = Self.root(configured.output) else { throw .init("the SDK \(toolchain.sdk) names no root:\n\(configured.said)") }
                    let image = package / (".build/image" as Path::Path)
                    let product: Path::Path
                    do { product = try Path::Path(validating: server.product.underlying) } catch { throw .init("the product \(server.product.underlying) is no file name: \(error)") }
                    remove(".build/image")
                    do {
                        try writing.write([], to: image / (".made" as Path::Path), intermediates: .created, options: .init())
                        try writing.copy(
                            from: root / ("usr/libexec/swift/linux-static" as Path::Path) / Release.Server.backtracer,
                            to: image / Release.Server.backtracer,
                            options: .init()
                        )
                    } catch {
                        throw .init("the image's build context \(image) was not made: \(error)")
                    }
                    let stripped = program.run([Self.objcopy(beside: swift).string, "--strip-debug", (bin / product).string, (image / product).string], in: package)
                    guard stripped.succeeded else { throw stripped.cause }
                    let resources = image / Release.Server.resources
                    let made = program.run(fixed + ["mkdir", "-p", resources.string], in: package)
                    guard made.succeeded else { throw made.cause }
                    let copied = program.run(
                        fixed + ["find", bin.string, "-maxdepth", "1", "-name", "*.resources", "-exec", "cp", "-R", "{}", resources.string + "/", ";"],
                        in: package
                    )
                    guard copied.succeeded else { throw copied.cause }
                },
                test: { input throws(Release.Server.Cause) in
                    let assignments = input.environment.merging(testing) { _, caller in caller }.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
                    let tested = program.run(fixed + assignments + [swift.string, "test", "--force-resolved-versions"], in: package)
                    guard tested.succeeded else { throw .init(Self.tail(tested)) }
                    return Self.summary(tested)
                }
            )
        }

        package static let waits = [30, 60, 120]

        package static func update(
            only: [Swift.String],
            run: ([Swift.String]) -> Release.Program.Output,
            remove: (Path::Path) -> Void,
            wait: (Swift.Int) -> Void = { _ in },
            say: (Swift.String) -> Void = { _ in }
        ) -> Release.Program.Output {
            let arguments = ["package", "update"] + only
            var output = run(arguments)
            var retries = 0
            func again() -> Swift.Bool {
                guard !output.succeeded, network(output), retries < waits.count else { return false }
                say("the update met a network fault; waiting \(waits[retries]) s, then trying again (retry \(retries + 1) of \(waits.count))")
                wait(waits[retries])
                retries += 1
                output = run(arguments)
                return true
            }
            while again() {}
            guard !output.succeeded, !network(output) else { return output }
            output = run(arguments)
            while again() {}
            guard !output.succeeded, only.isEmpty, !network(output) else { return output }
            for stale: Path::Path in [".build/workspace-state.json", ".build/checkouts", "Package.resolved"] { remove(stale) }
            return run(arguments)
        }

        package static func network(_ output: Release.Program.Output) -> Swift.Bool {
            let said = (output.error + "\n" + output.output).lowercased()
            return Self.faults.contains { said.contains($0) }
        }

        static let faults = [
            "failed to connect to", "operation too slow", "could not resolve host", "connection reset", "connection refused",
            "connection timed out", "operation timed out", "the remote end hung up", "early eof", "rpc failed",
            "unable to access", "ssl_error", "gnutls", "returned error: 5", "temporary failure in name resolution",
        ]

        static func root(_ configuration: Swift.String) -> Path::Path? {
            let prefix = "sdkRootPath: "
            return configuration.split(separator: "\n").first { $0.hasPrefix(prefix) }
                .flatMap { Path::Path(checking: Release.trimmed(Swift.String($0.dropFirst(prefix.count)))) }
        }

        static func objcopy(beside swift: Path::Path) -> Path::Path {
            guard let folder = swift.parent else { return "llvm-objcopy" }
            return folder / ("llvm-objcopy" as Path::Path)
        }

        static func summary(_ output: Release.Program.Output) -> [Swift.String] {
            (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
                .filter { $0.contains("skipped") || $0.contains("Test run with") || $0.hasPrefix("Executed ") }
                .map { Release.trimmed(Swift.String($0)) }
        }

        package static func release(_ toolchain: Release.Server.Toolchain) -> [Swift.String] {
            ["build", "-c", "release", "--swift-sdk", "\(toolchain.sdk)", "--triple", "\(toolchain.triple)"]
        }

        static func tail(_ output: Release.Program.Output) -> Swift.String {
            let lines = (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
            var seen = Swift.Set<Substring>()
            let errors = lines.filter { ($0.contains("error:") || $0.hasPrefix("✘") || $0.contains(" recorded an issue ") || $0.contains(" failed after ")) && seen.insert($0).inserted }.prefix(40)
            let last = lines.suffix(20).filter { !seen.contains($0) }
            let status = output.killed ? "\(output.exit): the process was killed, most often because it ran out of memory" : output.exit
            return (errors + last + [Substring(status)]).joined(separator: "\n")
        }
    }
#endif
