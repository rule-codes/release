#if Server
    import IETF_RFC_8259
    package import GitHub

    extension Release.Server {
        package enum Census: Sendable, Equatable {
            case green(head: Git.Object.ID, run: IETF.RFC.`3986`.URI?)

            case red(head: Git.Object.ID, detail: Swift.String)
        }
    }

    extension Release.Server.Census {
        package static let kind: Kind = .linux

        package static func repository(of remote: IETF.RFC.`3986`.URI) -> GitHub.Repository.Slug? {
            GitHub.Repository.Slug(remote: remote.description)
        }

        package static func question(_ repository: GitHub.Repository.Slug) throws(IETF.RFC.`3986`.Error) -> Release.Server.Question {
            Release.Server.Question(address: try IETF.RFC.`3986`.URI("https://rule.codes/repositories/checks.json?repository=\(repository)&kind=\(kind)"))
        }

        package static func answer(_ listed: Swift.String, at head: Git.Object.ID, later: (Git.Object.ID) -> Swift.Bool) -> Self? {
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(listed.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return nil
            }
            for check in value["checks"]?.array ?? [] where check["kind"]?.string == "\(kind)" {
                guard let checked = check["head"]?.string.flatMap(Git.Object.ID.init(rawValue:)) else { return nil }
                guard checked == head || later(checked) else { return nil }
                switch check["state"]?.string {
                case "green":
                    var run: IETF.RFC.`3986`.URI?
                    if let text = check["run"]?.string {
                        do { run = try IETF.RFC.`3986`.URI(text) } catch {}
                    }
                    return .green(head: checked, run: run)

                case "red": return .red(head: checked, detail: check["detail"]?.string ?? "")
                default: return nil
                }
            }
            return nil
        }
    }
#endif
