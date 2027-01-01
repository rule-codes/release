#if Command
    import Byte
    import File_System
    import File_System_Interface
    import IETF_RFC_8259
    import Path

    extension Release.Server.Builder {
        static func clear(
            _ folder: Path::Path,
            swift: Path::Path,
            caching: [Swift.String],
            fixed: [Swift.String],
            program: Process.Program,
            reading: File.System.Reading,
            writing: File.System.Writing,
            log: (Swift.String) -> Void
        ) throws(Release.Server.Cause) {
            let out = folder / (".build/out" as Path::Path)
            guard reading.exists(at: out) else { return }
            let dumped = program.run(fixed + [swift.string, "package"] + caching + ["--force-resolved-versions", "dump-pif"], in: folder)
            guard dumped.succeeded else { throw .init(Self.tail(dumped)) }
            guard let names = Self.names(in: dumped.output) else { throw .init("swift package dump-pif gave no description of the packages in \(folder)") }
            let folded = Swift.Set(names.map { $0.lowercased() })
            for entry in Self.built(in: out, reading: reading) where Self.renamed(entry.name, names: names, folded: folded) {
                do {
                    try writing.delete(at: entry.path, contents: .deleted)
                } catch {
                    throw .init("\(entry.path), built under another spelling of its name, was not removed: \(error)")
                }
                log("removed \(entry.path), built under another spelling of its name")
            }
        }

        static let suffixes = ["", "-t", "-p", "-Swift", "-test-runner"]

        static func names(in description: Swift.String) -> Swift.Set<Swift.String>? {
            let json = description.split(separator: "\n", omittingEmptySubsequences: false).drop { $0 != "[" }.joined(separator: "\n")
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(json.utf8.map(Byte.init(bitPattern:)))
            } catch {
                return nil
            }
            guard let objects = value.array else { return nil }
            var names: Swift.Set<Swift.String> = []
            for object in objects {
                guard let contents = object["contents"] else { continue }
                var found = [contents["name"], contents["projectName"]]
                for configuration in contents["buildConfigurations"]?.array ?? [] {
                    let settings = configuration["buildSettings"]
                    found += [settings?["PRODUCT_NAME"], settings?["PRODUCT_MODULE_NAME"], settings?["TARGET_NAME"]]
                }
                names.formUnion(found.compactMap { $0?.string }.filter { !$0.contains("$(") })
            }
            return names
        }

        static func renamed(_ file: Swift.String, names: Swift.Set<Swift.String>, folded: Swift.Set<Swift.String>) -> Swift.Bool {
            let ends = file.indices.filter { file[$0] == "." }
            for end in [file.endIndex] + ends.reversed() {
                let cut = file[..<end]
                for suffix in Self.suffixes where cut.hasSuffix(suffix) {
                    let stem = Swift.String(cut.dropLast(suffix.count))
                    if folded.contains(stem.lowercased()) { return !names.contains(stem) }
                }
            }
            return false
        }

        private static func built(in out: Path::Path, reading: File.System.Reading) -> [(name: Swift.String, path: Path::Path)] {
            func list(_ folder: Path::Path) -> [(name: Swift.String, path: Path::Path)] {
                let entries: [File.Directory.Entry]
                do { entries = try reading.list(at: File.Directory(folder)) } catch { return [] }
                return entries.compactMap { entry in entry.validPath.map { ("\(entry.name)", $0) } }
            }
            var found = list(out / ("Products" as Path::Path)).flatMap { list($0.path) }
            for entry in list(out / ("Intermediates.noindex" as Path::Path)) {
                if entry.name.hasPrefix("GeneratedModuleMaps") {
                    found += list(entry.path)
                } else if entry.name.hasSuffix(".build") {
                    found += list(entry.path).flatMap { list($0.path) }
                }
            }
            return found
        }
    }
#endif
