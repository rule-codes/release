#if Server
    import IETF_RFC_8259

    extension Release.Server {
        package enum Census: Sendable, Equatable {
            case green(head: Swift.String, run: Swift.String)

            case red(head: Swift.String, detail: Swift.String)
        }
    }

    extension Release.Server.Census {
        package static let address = "https://rule.codes/repositories/checks.json"

        package static let kind = "linux"

        package static func repository(of remote: Swift.String) -> Swift.String? {
            var path: Substring
            if let rest = remote.firstRange(of: "github.com/").map({ remote[$0.upperBound...] }) {
                path = rest
            } else if let rest = remote.firstRange(of: "github.com:").map({ remote[$0.upperBound...] }) {
                path = rest
            } else {
                return nil
            }
            while path.hasSuffix("/") { path = path.dropLast() }
            if path.hasSuffix(".git") { path = path.dropLast(4) }
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
            return parts.joined(separator: "/")
        }

        package static func question(_ repository: Swift.String) -> Release.Server.Question {
            Release.Server.Question(address: "\(address)?repository=\(repository)&kind=\(kind)")
        }

        package static func answer(_ listed: Swift.String, at head: Swift.String, later: (Swift.String) -> Bool) -> Self? {
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(listed.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return nil
            }
            for check in value["checks"]?.array ?? [] where check["kind"]?.string == kind {
                guard let checked = check["head"]?.string, !checked.isEmpty, !head.isEmpty else { return nil }
                guard checked == head || later(checked) else { return nil }
                switch check["state"]?.string {
                case "green": return .green(head: checked, run: check["run"]?.string ?? "")
                case "red": return .red(head: checked, detail: check["detail"]?.string ?? "")
                default: return nil
                }
            }
            return nil
        }
    }
#endif
