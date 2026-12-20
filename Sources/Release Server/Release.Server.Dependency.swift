#if Server
    extension Release.Server {
        public struct Dependency: Sendable, Equatable {
            public let repository: IETF.RFC.`3986`.URI

            public let live: IETF.RFC.`3986`.URI

            public init(repository: IETF.RFC.`3986`.URI, live: IETF.RFC.`3986`.URI) {
                self.repository = repository
                self.live = live
            }
        }
    }

    extension Release.Server.Dependency {
        static let shortest = 7

        static func runs(_ head: Git.Object.ID, in body: Swift.String) -> Swift.Bool {
            let full = "\(head)".lowercased()
            let words = body.lowercased().split { !$0.isHexDigit }
            return words.contains { $0.count >= Self.shortest && full.hasPrefix($0) }
        }

        func unmet(_ machine: Release.Server.Machine) async -> Swift.String? {
            let head: Git.Object.ID
            do throws(Release.Server.Cause) { head = try machine.source.head(of: repository) } catch {
                return "the head of main of \(repository) could not be read:\n\(error.text)"
            }
            let answer = await machine.web.ask(.init(address: live))
            guard answer.status?.code == 200 else {
                return "\(live) answers \(answer.code), so it is not known whether \(repository) runs \(head)"
            }
            guard Self.runs(head, in: answer.body) else {
                return "\(repository) pushed \(head) to main, but \(live) does not name it as the commit it runs"
            }
            machine.log("\(repository) runs \(head), the head of its main")
            return nil
        }
    }
#endif
