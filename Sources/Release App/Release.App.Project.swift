#if App
    import Kernel_File
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Project: Project.Interface, Sendable {
            public protocol Interface {
                func settings(of target: Swift.String, in project: Path::Path) -> [Swift.String: Swift.String]?

                func products(of target: Swift.String, in project: Path::Path) -> [Package.Product.Name]?
            }
        }
    }

    extension Release.App.Project {
        public func settings(_ app: Release.App, repository: Path::Path, read: (Path::Path) -> Swift.String?) -> [Swift.String: Swift.String]? {
            let file = repository / app.settings
            if app.settings.string.hasSuffix(".xcconfig") { return read(file).map(Release.App.Project.configuration) }
            return settings(of: app.name, in: file)
        }

        public static func configuration(_ text: Swift.String) -> [Swift.String: Swift.String] {
            var settings: [Swift.String: Swift.String] = [:]
            for line in text.split(separator: "\n") {
                guard !line.hasPrefix("//"), let equals = line.firstIndex(of: "=") else { continue }
                let key = Swift.String(line[..<equals].trimming(where: \.isWhitespace))
                guard !key.isEmpty, !key.contains("["), !key.contains(" ") else { continue }
                settings[key] = Swift.String(line[line.index(after: equals)...].trimming(where: \.isWhitespace))
            }
            return settings
        }

        public static func platform(manifest: Swift.String) -> Swift.String? {
            guard let match = manifest.firstMatch(of: /\.macOS\(\s*(?:\.v(\d+)(?:_(\d+))?|"([0-9.]+)")\s*\)/) else { return nil }
            if let quoted = match.output.3 { return version(Swift.String(quoted)).map(Swift.String.init).joined(separator: ".") }
            guard let major = match.output.1 else { return nil }
            return "\(major).\(match.output.2 ?? "0")"
        }

        public static func version(_ text: Swift.String) -> [Int] {
            var numbers = text.split(separator: ".").compactMap { Int($0) }
            while numbers.count > 1, numbers.last == 0 { numbers.removeLast() }
            if numbers.count == 1 { numbers.append(0) }
            return numbers
        }
    }
#endif
