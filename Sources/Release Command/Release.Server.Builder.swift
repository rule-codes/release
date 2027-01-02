#if Command
    import Environment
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
            cache: Path::Path,
            program: Process.Program,
            log: @escaping @Sendable (Swift.String) -> Void,
            reading: File.System.Reading = .system,
            writing: File.System.Writing = .system
        ) -> Self {
            let fixed = Self.environment(home: home)
            let toolchain = server.toolchain
            let release = Self.release(toolchain)
            let caching = ["--cache-path", cache.string]
            @Sendable func run(_ arguments: [Swift.String]) -> Process.Output { program.run(fixed + [swift.string] + arguments, in: package) }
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
                        caching: caching,
                        fetch: { program.run(fixed + Self.fetching($0), in: package).succeeded },
                        run: run,
                        remove: remove,
                        wait: { _ = program.run(fixed + ["sleep", "\($0)"], in: package) },
                        say: log
                    )
                    guard updated.succeeded else { throw .init(Self.tail(updated)) }
                    return Release.Server.Pin.pins(in: Release.Server.Command.read(package / ("Package.resolved" as Path::Path)) ?? "")
                },
                fetch: { _ throws(Release.Server.Cause) in
                    guard let page = server.page else { return }
                    try Self.resolve(client: page, swift: swift, caching: caching, fixed: fixed, package: package, program: program)
                },
                clear: { _ in remove(".build/image") },
                build: { _ throws(Release.Server.Cause) in
                    try Self.clear(package, swift: swift, caching: caching, fixed: fixed, program: program, reading: reading, writing: writing, log: log)
                    if !run(["sdk", "list"]).output.split(separator: "\n").contains(Substring("\(toolchain.sdk)")) {
                        let installed = run(["sdk", "install", "\(toolchain.bundle)", "--checksum", toolchain.checksum.hex])
                        guard installed.succeeded else { throw installed.cause }
                    }
                    let built = run(release + caching + ["--product", server.product.underlying, "--force-resolved-versions"])
                    guard built.succeeded else { throw .init(Self.tail(built)) }
                    let shown = Swift.String(run(release + caching + ["--show-bin-path"]).output.trimming(where: \.isWhitespace))
                    guard let bin = Path::Path(checking: shown) else { throw .init("swift build names no folder of its products:\n\(shown)") }
                    let configured = run(["sdk", "configure", "--show-configuration", "\(toolchain.sdk)", "\(toolchain.triple)"])
                    guard let root = Self.root(configured.output) else { throw .init("the SDK \(toolchain.sdk) names no root:\n\(configured.said)") }
                    let image = package / (".build/image" as Path::Path)
                    let product: Path::Path
                    do { product = try Path::Path(validating: server.product.underlying) } catch { throw .init("the product \(server.product.underlying) is no file name: \(error)") }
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
                    let copied = program.run(fixed + Self.copying(from: bin, to: resources), in: package)
                    guard copied.succeeded else { throw copied.cause }
                },
                page: { _ throws(Release.Server.Cause) in
                    guard let page = server.page else { return }
                    let image = package / (".build/image" as Path::Path)
                    let folder = package / page.folder
                    let made = program.run(fixed + ["mkdir", "-p", image.string], in: package)
                    guard made.succeeded else { throw made.cause }
                    try Self.clear(folder, swift: swift, caching: caching, fixed: fixed, program: program, reading: reading, writing: writing, log: log)
                    try Self.build(client: page, toolchain: toolchain, swift: swift, caching: caching, fixed: fixed, package: package, image: image, program: program)
                },
                test: { input throws(Release.Server.Cause) in
                    let tested = program.run(fixed + Self.testing(swift, caching: caching, environment: input.environment), in: package)
                    guard tested.succeeded else { throw .init(Self.tail(tested)) }
                },
                require: { input throws(Release.Server.Cause) in
                    let arguments = Self.testing(swift, caching: caching, environment: input.environment) + ["--filter", input.test.filter]
                    let tested = program.run(fixed + arguments, in: package)
                    guard tested.succeeded else { throw .init(Self.tail(tested)) }
                    if let unmet = Self.unmet(tested) { throw .init(unmet) }
                }
            )
        }

        static func resolve(
            client page: Release.Server.Page,
            swift: Path::Path,
            caching: [Swift.String],
            fixed: [Swift.String],
            package: Path::Path,
            program: Process.Program
        ) throws(Release.Server.Cause) {
            let folder = package / page.folder
            try Self.pin(folder, as: package)
            let opened = program.run(Self.opening, in: folder)
            guard opened.succeeded else { throw opened.cause }
            let resolved = Self.settled { program.run(fixed + [swift.string, "package"] + caching + ["resolve", "--force-resolved-versions"], in: folder) }
            guard resolved.succeeded else { throw .init(tail(resolved)) }
        }

        static func build(
            client page: Release.Server.Page,
            toolchain: Release.Server.Toolchain,
            swift: Path::Path,
            caching: [Swift.String],
            fixed: [Swift.String],
            package: Path::Path,
            image: Path::Path,
            program: Process.Program
        ) throws(Release.Server.Cause) {
            let folder = package / page.folder
            let build = fixed + [swift.string, "build", "-c", "release", "--swift-sdk", "swift-\(toolchain.version)-RELEASE_wasm-embedded", "-Xswiftc", "-Osize"] + caching
            let built = Self.settled { program.run(build + ["--product", page.product.underlying], in: folder) }
            guard built.succeeded else { throw .init(tail(built)) }
            let shown = Swift.String(program.run(build + ["--show-bin-path"], in: folder).output.trimming(where: \.isWhitespace))
            guard !shown.isEmpty else { throw .init("swift build names no folder of the web client \(page.product.underlying)") }
            let file = page.product.underlying + ".wasm"
            let features = Release.Server.Page.features.map { "--enable-" + $0 }
            let stripping = ["--strip-debug", "--strip-producers", "--strip-target-features"]
            let small = program.run(["wasm-opt", "-Oz"] + stripping + features + ["\(shown)/\(file)", "-o", "\(image)/\(file)"], in: folder)
            guard small.succeeded else { throw small.cause }
        }

        static func settled(_ build: () -> Process.Output) -> Process.Output {
            let first = build()
            guard !first.succeeded, (first.error + first.output).contains("exhausted attempts to resolve the dependencies graph") else { return first }
            return build()
        }

        static let opening = ["chmod", "-R", "u+w", "."]

        package static func pin(_ folder: Path::Path, as package: Path::Path) throws(Release.Server.Cause) {
            let resolved: Path::Path = "Package.resolved"
            guard let pins = Release.Server.Command.read(package / resolved) else { throw .init("the server has no pins at \(package / resolved)") }
            try Release.Server.Command.write(pins, folder / resolved)
        }

        package static func environment(home: Path::Path) -> [Swift.String] {
            ["env", "-i", "HOME=\(home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "SWIFT_DETERMINISTIC_HASHING=1"]
        }

        package static func testing(_ swift: Path::Path, caching: [Swift.String], environment: [Environment.Name: Swift.String]) -> [Swift.String] {
            environment.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
                + [swift.string, "test"] + caching + ["--force-resolved-versions"]
        }

        package static func unmet(_ output: Process.Output) -> Swift.String? {
            let lines = (output.output.split(separator: "\n") + output.error.split(separator: "\n")).map { plain($0) }
            if lines.contains(where: { $0.contains("No matching test cases were run") }) { return "no test matches the name" }
            let skipped = lines.filter { line in
                let said = line.drop { $0 != " " }.drop { $0 == " " }
                return (said.hasPrefix("Test ") || said.hasPrefix("Suite "))
                    && (said.hasSuffix(" skipped.") || said.hasSuffix(" skipped") || said.contains(" skipped: "))
            }
            return skipped.isEmpty ? nil : "it was skipped:\n" + skipped.joined(separator: "\n")
        }

        package static func copying(from bin: Path::Path, to resources: Path::Path) -> [Swift.String] {
            [
                "find", bin.string, "-maxdepth", "1", "(", "-name", "*.resources", "-o", "-name", "*.bundle", ")",
                "-exec", "cp", "-R", "{}", resources.string + "/", ";",
            ]
        }

        package static let waits = [30, 60, 120]

        package static func fetching(_ only: [Swift.String]) -> [Swift.String] {
            let script = """
                set -e
                if [ $# -eq 0 ]; then set -- $(ls .build/checkouts); fi
                clones=$(for name in "$@"; do
                    if [ -d ".build/checkouts/$name" ]; then git -C ".build/checkouts/$name" config remote.origin.url; fi
                done)
                printf '%s\\n' "$clones" | xargs -P 16 -I{} git -C {} fetch --quiet --prune --no-tags
                used=$(sed -n 's|^[[:space:]]*url = .*/||p' .build/checkouts/*/.git/config)
                test -n "$used"
                ls .build/repositories | grep -vxF "$used" | while read -r unused; do rm -rf ".build/repositories/$unused"; done
                """
            return ["sh", "-c", script, "fetch"] + only
        }

        package static func update(
            only: [Swift.String],
            caching: [Swift.String],
            fetch: ([Swift.String]) -> Swift.Bool,
            run: ([Swift.String]) -> Process.Output,
            remove: (Path::Path) -> Void,
            wait: (Swift.Int) -> Void = { _ in },
            say: (Swift.String) -> Void = { _ in }
        ) -> Process.Output {
            if fetch(only) {
                let output = run(["package"] + caching + ["--disable-dependency-cache", "--skip-update", "update"] + only)
                if output.succeeded || output.signaled { return output }
                say("SwiftPM did not resolve the packages fetched for it, so it fetches them itself:\n\(tail(output))")
            } else {
                say("the packages were not fetched side by side, so SwiftPM fetches them itself, one after the other")
            }
            let arguments = ["package"] + caching + ["update"] + only
            var output = run(arguments)
            for pause in waits {
                guard !output.succeeded, network(output) else { break }
                say("the update met a network fault; waiting \(pause) s, then trying again")
                wait(pause)
                output = run(arguments)
            }
            guard !output.succeeded, !output.signaled, only.isEmpty, !network(output) else { return output }
            for stale: Path::Path in [".build/workspace-state.json", ".build/checkouts", "Package.resolved"] { remove(stale) }
            return run(arguments)
        }

        package static func network(_ output: Process.Output) -> Swift.Bool {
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
                .flatMap { Path::Path(checking: Swift.String($0.dropFirst(prefix.count).trimming(where: \.isWhitespace))) }
        }

        static func objcopy(beside swift: Path::Path) -> Path::Path {
            guard let folder = swift.parent else { return "llvm-objcopy" }
            return folder / ("llvm-objcopy" as Path::Path)
        }

        package static func release(_ toolchain: Release.Server.Toolchain) -> [Swift.String] {
            ["build", "-c", "release", "--swift-sdk", "\(toolchain.sdk)", "--triple", "\(toolchain.triple)"]
        }

        package static func tail(_ output: Process.Output) -> Swift.String {
            let lines = Swift.Array((output.output.split(separator: "\n") + output.error.split(separator: "\n")).map { plain($0) }.enumerated())
            var seen: Swift.Set<Swift.String> = []
            let errors = lines.filter { line in
                (line.element.contains("error:") || line.element.contains(" recorded an issue ")) && !Self.echoes.contains(line.element) && seen.insert(line.element).inserted
            }
            let named = errors.filter { !$0.element.contains("failed with a nonzero exit code") }
            var shown: [Swift.String] = []
            var taken: Swift.Set<Swift.Int> = []
            for error in (named.isEmpty ? errors : named).prefix(40) {
                shown.append(error.element)
                guard error.element.contains(" recorded an issue ") else { continue }
                for line in lines.drop(while: { $0.offset <= error.offset }).prefix(12) {
                    guard taken.count < Self.all, Self.detail(line.element) else { break }
                    taken.insert(line.offset)
                    shown.append(line.element)
                }
            }
            let last = lines.suffix(20)
                .filter { !taken.contains($0.offset) && !seen.contains($0.element) && !Self.echoes.contains($0.element) }
                .map(\.element)
            let status = output.status == .signaled(signal: 9) ? "\(output.exit): the process was killed, most often because it ran out of memory" : output.exit
            return (last + [status] + shown).joined(separator: "\n")
        }

        static let echoes = ["error: Build failed", "error: fatalError"]

        static let all = 40

        static func detail(_ line: Swift.String) -> Swift.Bool {
            line.hasPrefix("↳") || line.hasPrefix("±") || line.hasPrefix("  ")
        }

        package static func plain(_ line: Substring) -> Swift.String {
            var text = ""
            var rest = line
            while let code = rest.firstRange(of: "\u{1B}[") {
                text += rest[..<code.lowerBound]
                rest = rest[code.upperBound...].drop { $0 != "m" }.dropFirst()
            }
            return text + rest
        }
    }
#endif
