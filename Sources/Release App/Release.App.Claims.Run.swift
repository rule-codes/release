#if App
    import IETF_RFC_8259

    extension Release.App.Claims {
        struct Run {
            var suites: [Swift.String: Swift.String] = [:]
            var functions: [(id: Swift.String, name: Swift.String)] = []
            var ended: [Swift.String: [Swift.String]] = [:]

            init(events: Swift.String) {
                for line in events.split(separator: "\n") {
                    let record: IETF.RFC.`8259`.Value
                    do throws(IETF.RFC.`8259`.Error) {
                        record = try IETF.RFC.`8259`.Decode.parse(Swift.Array(line.utf8).map(Byte.init(bitPattern:)))
                    } catch {
                        continue
                    }
                    guard let payload = record["payload"] else { continue }
                    let kind = record["kind"]?.string
                    let name = payload["displayName"]?.string ?? payload["name"]?.string
                    if kind == "test", let id = payload["id"]?.string, let name {
                        if payload["kind"]?.string == "suite" { suites[id] = name } else { functions.append((id, name)) }
                    } else if kind == "event", payload["kind"]?.string == "testEnded", let id = payload["testID"]?.string {
                        ended[id, default: []] += (payload["messages"]?.array ?? []).compactMap { $0["symbol"]?.string }
                    }
                }
            }
        }
    }

    extension Release.App.Claims.Run {
        func failure(_ test: Swift.String) -> Swift.String? {
            let found = Swift.Set(functions.map(\.id)).filter { name(of: $0) == test }
            guard let id = found.first else { return "no such test" }
            guard found.count == 1 else { return "more than one test has this name" }
            guard let symbols = ended[id] else { return "did not finish" }
            return symbols == ["pass"] ? nil : "did not pass"
        }

        func name(of id: Swift.String) -> Swift.String {
            let name = functions.first { $0.id == id }?.name ?? ""
            let suite = suites.keys.lazy.filter { id.hasPrefix($0 + "/") }.max { $0.count < $1.count }.flatMap { suites[$0] }
            return "\(suite ?? "")/\(name)"
        }
    }
#endif
