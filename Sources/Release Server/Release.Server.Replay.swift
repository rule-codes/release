#if Server
    internal import IETF_RFC_2104

    extension Release.Server {
        public struct Replay: Sendable, Hashable {
            public let census: IETF.RFC.`3986`.URI

            public let secret: Keychain.Item

            public let except: [Check.Request]

            public let passes: Cardinal

            public let repeats: Cardinal

            public let settle: Swift.Duration

            public init(
                census: IETF.RFC.`3986`.URI,
                secret: Keychain.Item,
                except: [Check.Request] = [],
                passes: Cardinal = 5,
                repeats: Cardinal = 5,
                settle: Swift.Duration = .seconds(10)
            ) {
                self.census = census
                self.secret = secret
                self.except = except
                self.passes = passes
                self.repeats = repeats
                self.settle = settle
            }
        }
    }

    extension Release.Server.Replay {

        static let cut: Swift.Duration = .milliseconds(5)

        static func resident(in text: Swift.String) -> Int64? {
            text.split(separator: "\n").lazy.compactMap { line -> Int64? in
                guard line.hasPrefix("VmRSS:") else { return nil }
                guard let kibibytes = Int64(line.dropFirst("VmRSS:".count).filter(\.isNumber)) else { return nil }
                return kibibytes * 1024
            }.max()
        }

        static func document(_ subject: Subject, resident: [Int64], running: Int64) -> Swift.String {
            let run = "https://github.com/\(subject.repository)/commit/\(subject.commit)"
            let readings = resident.map { "\($0)" }.joined(separator: ",")
            return #"{"repository":"\#(subject.repository)","sha":"\#(subject.commit)","run":"\#(run)","resident":[\#(readings)],"running":\#(running)}"#
        }

        static func signature(of body: Swift.String, secret: Swift.String) -> Swift.String {
            let code = IETF.RFC.`2104`.HMAC(.sha256).code(for: Swift.Array(body.utf8), key: Swift.Array(secret.utf8))
            let digits = Swift.Array("0123456789abcdef")
            return "sha256=" + Swift.String(code.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0x0F)]] })
        }
    }

    extension Release.Server.Check {
        func replayed(
            _ replay: Release.Server.Replay,
            of subject: Release.Server.Replay.Subject,
            asking requests: [Request],
            at address: IETF.RFC.`3986`.URI.Authority,
            _ names: Names,
            _ machine: Release.Server.Machine
        ) async {
            let load = requests.filter { !replay.except.contains($0) }
            guard let before = resident(names, machine) else { return }
            var resident = [before]
            var pass: Cardinal = .zero
            while pass < replay.passes {
                var time: Cardinal = .zero
                while time < replay.repeats {
                    for request in load { _ = await ask(request, at: address, machine) }
                    time += .one
                }
                guard let after = self.resident(names, machine) else { return }
                resident.append(after)
                pass += .one
            }
            for request in load { await cut(request, at: address, machine) }
            await machine.pause(replay.settle)
            guard let running = statements(names, machine) else { return }
            machine.log("replay: resident memory before the load and after each pass: \(resident.map { "\($0 >> 20)" }.joined(separator: ", ")) MiB; \(running) statements still ran after it")
            await post(Release.Server.Replay.document(subject, resident: resident, running: running), for: replay, machine)
        }

        private func resident(_ names: Names, _ machine: Release.Server.Machine) -> Int64? {
            do throws(Release.Server.Cause) {
                let status = try machine.engine.execute(["sh", "-c", "cat /proc/[0-9]*/status 2>/dev/null; true"], in: names.server)
                guard let bytes = Release.Server.Replay.resident(in: status) else {
                    machine.log("replay: no resident memory was read; nothing is posted")
                    return nil
                }
                return bytes
            } catch {
                machine.log("replay: the server's memory could not be read; nothing is posted:\n\(error.text)")
                return nil
            }
        }

        private func cut(_ request: Request, at address: IETF.RFC.`3986`.URI.Authority, _ machine: Release.Server.Machine) async {
            let question: Release.Server.Question
            do throws(IETF.RFC.`3986`.Error) { question = try request.question(at: address) } catch { return }
            _ = await machine.web.ask(
                .init(
                    method: question.method,
                    address: question.address,
                    headers: question.headers,
                    body: question.body,
                    route: question.route,
                    timeout: Release.Server.Replay.cut
                )
            )
        }

        private func statements(_ names: Names, _ machine: Release.Server.Machine) -> Int64? {
            let statement = "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND pid <> pg_backend_pid() AND state <> 'idle'"
            let arguments = ["psql", "--host", "127.0.0.1", "--username", "postgres", "--dbname", database.name, "--no-align", "--tuples-only", "--command", statement]
            do throws(Release.Server.Cause) {
                let text = try machine.engine.execute(arguments, in: names.database)
                guard let count = Int64(text.filter(\.isNumber)) else {
                    machine.log("replay: the database did not say how many statements run; nothing is posted")
                    return nil
                }
                return count
            } catch {
                machine.log("replay: the running statements could not be counted; nothing is posted:\n\(error.text)")
                return nil
            }
        }

        private func post(_ document: Swift.String, for replay: Release.Server.Replay, _ machine: Release.Server.Machine) async {
            let secret: Swift.String
            do throws(Release.Server.Cause) {
                guard let held = try machine.secret(replay.secret) else {
                    let account = replay.secret.account.map { ", account \($0)" } ?? ""
                    machine.log("WARNING, replay: nothing was posted: the login keychain holds no item of service \(replay.secret.service)\(account)")
                    return
                }
                secret = held
            } catch {
                machine.log("WARNING, replay: nothing was posted:\n\(error.text)")
                return
            }
            let headers: [IETF.RFC.`9110`.Field]
            do throws(IETF.RFC.`9110`.Field.Error) {
                headers = [
                    try .init(name: "Content-Type", value: "application/vnd.census.replay+json"),
                    try .init(name: "X-Hub-Signature-256", value: Release.Server.Replay.signature(of: document, secret: secret)),
                    try .init(name: "User-Agent", value: "release"),
                ]
            } catch {
                machine.log("WARNING, replay: nothing was posted: a header could not be written: \(error)")
                return
            }
            let answer = await machine.web.ask(.init(method: .post, address: replay.census, headers: headers, body: document))
            guard answer.status?.code == 201 else {
                machine.log("WARNING, replay: the census did not take it: \(answer.code) \(answer.body.prefix(200)) \(answer.failure)")
                return
            }
            machine.log("replay: the census holds it: \(answer.body.prefix(200))")
        }
    }
#endif
