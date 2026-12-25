#if Command
    import Git
    import Path

    extension Release.Server.Ledger {
        static func file(_ path: Path::Path) -> Self {
            Self(
                commit: { input in noted("\(input.image)", in: Release.Server.Command.read(path) ?? "") },
                keep: { input throws(Release.Server.Cause) in
                    let before: Swift.String = Release.Server.Command.read(path) ?? ""
                    let line: Swift.String = "\(input.image) \(input.commit)\n"
                    try Release.Server.Command.write(before + line, path)
                }
            )
        }

        private static func noted(_ image: Swift.String, in text: Swift.String) -> Git.Object.ID? {
            for line in text.split(separator: "\n").reversed() {
                let fields: [Swift.Substring] = line.split(separator: " ")
                guard fields.count == 2, Swift.String(fields[0]) == image else { continue }
                return Release.Server.Command.object(Swift.String(fields[1]))
            }
            return nil
        }
    }
#endif
