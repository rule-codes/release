#if App
    import Kernel_File
    import File_System
    public import Licensing_Acknowledgements
    import Package_Manager
    import Package_Manager_Model

    extension Release.App {
        public func acknowledgements(repository: Path::Path, on machine: Machine) throws(Release.App.Failure) -> Licensing.Acknowledgements {
            guard let direct else { throw .init("\(name) declares no acknowledgements file") }
            guard let products = machine.project.products(of: name, in: repository / settings) else {
                throw .init("\(repository / settings) has no target \(name)")
            }
            let roots = products + [Package.Product.Name(_unchecked: direct.command)]
            try machine.execute(["swift", "package", "resolve"], in: repository)
            guard let resolved = machine.text(repository / ("Package.resolved" as Path::Path)) else { throw .init("Package.resolved has no pins") }
            let checkouts = Self.checkouts(resolved: resolved, repository: repository)
            guard let root = Self.evaluation(repository, on: machine) else { throw .init("swift package dump-package failed in \(repository)") }
            let shipped = Licensing.Acknowledgements.Shipped(products: roots, root: root) { identity in
                checkouts[identity].flatMap { Self.evaluation($0, on: machine) }
            }
            guard shipped.missing.isEmpty else {
                throw .init("\(name) links \(shipped.missing.map(\.underlying).joined(separator: ", ")), which the root package does not declare")
            }
            var entries: [Licensing.Acknowledgements.Entry] = []
            for (identity, checkout) in checkouts where shipped.packages.contains(identity) {
                let reason = unlicensed[identity]
                if reason == .own { continue }
                let found = machine.list(checkout).map { "\($0.name)" }.sorted()
                func texts(_ names: Swift.Set<Swift.String>) -> [Swift.String] {
                    found.filter { names.contains(Swift.String($0.lowercased().prefix { $0 != "." })) }.compactMap { file in
                        Path::Path(checking: "\(checkout.string)/\(file)").flatMap(machine.text).map {
                            Swift.String(Swift.String($0.map { $0 == "\r\n" ? "\n" : $0 }).trimming(where: \.isWhitespace))
                        }
                    }
                }
                let licenses = texts(["license", "licence", "copying"])
                let notices = texts(["notice"])
                let license: Licensing.Acknowledgements.License =
                    if let first = licenses.first {
                        .init(text: first)
                    } else if case .pending(let why) = reason {
                        .pending(why)
                    } else {
                        .missing
                    }
                entries.append(.init(identity: identity, license: license, licenses: licenses, notices: notices))
            }
            return .init(name: name, entries: entries)
        }

        static func checkouts(resolved: Swift.String, repository: Path::Path) -> [Package.Dependency.Evaluation.Identity: Path::Path] {
            let file: Package.Resolved
            do { file = try Package.Resolved(parsing: resolved) } catch { return [:] }
            var checkouts: [Package.Dependency.Evaluation.Identity: Path::Path] = [:]
            for pin in file.pins {
                guard let folder = pin.location.split(separator: "/").last.map({ $0.hasSuffix(".git") ? $0.dropLast(4) : $0 }),
                    let checkout = Path::Path(checking: "\(repository.string)/.build/checkouts/\(folder)")
                else { continue }
                checkouts[.init(_unchecked: pin.identity.underlying)] = checkout
            }
            return checkouts
        }

        static func evaluation(_ directory: Path::Path, on machine: Machine) -> Package.Manifest.Evaluation? {
            do {
                return try Package.Manager().evaluation(at: File.Directory(directory), timeout: .seconds(180)) { configuration throws(Process.Error) in
                    try machine.program.running(configuration)
                }
            } catch { return nil }
        }

        public func acknowledged(repository: Path::Path, on machine: Machine) -> (notices: Licensing.Acknowledgements?, failure: Swift.String?) {
            guard let direct else { return (nil, "\(name) declares no acknowledgements file") }
            let notices: Licensing.Acknowledgements
            do throws(Release.App.Failure) {
                notices = try acknowledgements(repository: repository, on: machine)
            } catch {
                return (nil, error.description)
            }
            if !notices.failures.isEmpty { return (notices, notices.failures.joined(separator: "; ")) }
            guard machine.text(repository / direct.acknowledgements) == notices.text else {
                return (notices, "\(direct.acknowledgements) is stale; acknowledge \(identifier) again")
            }
            return (notices, nil)
        }
    }
#endif
