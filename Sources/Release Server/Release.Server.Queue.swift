#if Server
    extension Release.Server {
        struct Queue: Sendable, Equatable {
            // swift-linter:disable:next raw concept
            // REASON: a folder on this machine handed to mkdir, ls, cat and rm as written, the same way the driver hands the clone.
            let folder: Swift.String

            let ticket: Int
        }
    }

    extension Release.Server.Queue {
        static let interval = 10

        static let attempts = 100

        static func folder(beside clone: Swift.String) -> Swift.String { clone + ".releases" }

        static func enter(_ driver: Release.Server.Driver) -> Self? {
            let folder = folder(beside: driver.clone)
            guard driver.run(["mkdir", "-p", folder], nil).status == 0 else {
                driver.log("the release queue \(folder) could not be made; this release does not wait for others")
                return nil
            }
            for _ in 0..<attempts {
                let ticket = (numbers(in: folder, driver).max() ?? 0) + 1
                let taken = driver.run(["sh", "-c", "set -C; echo \"$PPID\" > \"$1\"", "sh", "\(folder)/\(ticket)"], nil)
                if taken.status == 0 { return Self(folder: folder, ticket: ticket) }
            }
            driver.log("no ticket could be taken in the release queue \(folder); this release does not wait for others")
            return nil
        }

        func wait(_ driver: Release.Server.Driver) async throws(Release.Server.Failure) {
            var announced = false
            while true {
                let others = live(driver)
                try replaced(among: others)
                guard others.contains(where: { $0.ticket < ticket }) else { return }
                if !announced {
                    driver.log("another release of this product runs; this release waits for its turn as ticket \(ticket)")
                    announced = true
                }
                await driver.pause(Self.interval)
            }
        }

        func replaced(_ driver: Release.Server.Driver) throws(Release.Server.Failure) {
            try replaced(among: live(driver))
        }

        func replaced(among others: [(ticket: Int, process: Swift.String)]) throws(Release.Server.Failure) {
            guard let newest = others.lazy.filter({ $0.ticket > ticket }).max(by: { $0.ticket < $1.ticket }) else { return }
            throw .replaced("the release queued after it as ticket \(newest.ticket), by process \(newest.process)")
        }

        func leave(_ driver: Release.Server.Driver) {
            _ = driver.run(["rm", "-f", "\(folder)/\(ticket)"], nil)
        }

        func live(_ driver: Release.Server.Driver) -> [(ticket: Int, process: Swift.String)] {
            Self.numbers(in: folder, driver).filter { $0 != ticket }.compactMap { other in
                let path = "\(folder)/\(other)"
                let process = Release.Server.trimmed(driver.run(["cat", path], nil).output)
                guard process.isEmpty || driver.run(["kill", "-0", process], nil).status == 0 else {
                    _ = driver.run(["rm", "-f", path], nil)
                    return nil
                }
                return (other, process)
            }
        }

        static func numbers(in folder: Swift.String, _ driver: Release.Server.Driver) -> [Int] {
            driver.run(["ls", folder], nil).output.split(separator: "\n").compactMap { Int(Release.Server.trimmed(Swift.String($0))) }
        }
    }
#endif
