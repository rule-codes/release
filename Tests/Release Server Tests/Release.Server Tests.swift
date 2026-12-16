#if Server
    import File_System
    import File_System_Interface
    import Path
    import Process
    import Process_Interface
    import Synchronization
    import Testing
    @testable import Release_Server

    final class Stand: Sendable {
        let ran = Mutex<[Swift.String]>([])
        let deploys: Bool
        let healthy: Bool
        let runs: Bool
        let passes: Bool
        let refusals: Int
        let checked = Mutex(0)
        let folder: Swift.String
        let stale: Bool?
        let places = Mutex<[(line: Swift.String, directory: Swift.String?)]>([])
        let values: Release.Server.Check?
        let image: Image
        let created = Mutex(0)
        let asked = Mutex(0)
        let logged = Mutex<[Swift.String]>([])
        let testing: [Swift.String]
        let kept: Bool
        let clock = Mutex(0)
        let queued: Mutex<[Int: Swift.String]>
        let arrival: (after: Int, ticket: Int, process: Swift.String)?
        let departs: Int
        let head: Swift.String
        let listed = Mutex(0)
        let killed = Mutex(0)
        let census: Swift.String?
        let later: Set<Swift.String>

        struct Image: Sendable {
            var answers: [Swift.String: Swift.String] = [:]
            var map: Swift.String = ""
            var creations = 0
            var waits = 0
            var running = true
            var published = true
        }

        init(
            deploys: Bool = true,
            healthy: Bool = true,
            runs: Bool = true,
            passes: Bool = true,
            refusals: Int = 0,
            folder: Swift.String = "",
            stale: Bool? = false,
            values: Release.Server.Check? = nil,
            image: Image = Image(),
            testing: [Swift.String] = [],
            kept: Bool = false,
            queued: [Int: Swift.String] = [:],
            arrival: (after: Int, ticket: Int, process: Swift.String)? = nil,
            departs: Int = .max,
            head: Swift.String = "",
            census: Swift.String? = nil,
            later: Set<Swift.String> = []
        ) {
            self.census = census
            self.later = later
            self.queued = Mutex(queued)
            self.arrival = arrival
            self.departs = departs
            self.head = head
            self.kept = kept
            self.testing = testing
            self.values = values
            self.image = image
            self.folder = folder
            self.stale = stale
            self.deploys = deploys
            self.healthy = healthy
            self.refusals = refusals
            self.runs = runs
            self.passes = passes
        }

        var release: Release.Server {
            Release.Server(
                product: "product",
                repository: "https://github.com/owner/product.git",
                image: "ghcr.io/owner/product",
                deploy: "deploy",
                health: "https://example.com/health",
                toolchain: .init(version: "6.4.2", sdk: "the-sdk", bundle: "https://example.com/sdk.tar.gz", checksum: "abc"),
                folder: folder,
                check: values
            )
        }

        var package: Swift.String { folder.isEmpty ? "/clone" : "/clone/" + folder }

        var driver: Release.Server.Driver {
            Release.Server.Driver(
                running: Process.Running { input throws(Process.Error) in
                    let made = self.run(input.configuration.arguments, input.configuration.directory.map { Swift.String($0) })
                    return Process.Output(status: .exited(code: made.status), stdout: Array(made.output.utf8), stderr: Array(made.error.utf8))
                },
                reading: File.System.Reading(
                    exists: { input in input.path.string == "/clone/.git" },
                    info: { _ throws(Kernel.File.Stats.Error) in throw .handle(.invalid) },
                    bytes: { input throws(File.System.Read.Full.Error) in
                        guard input.path.string == "/home/deploy/Dockerfile" else { throw .isDirectory(input.path) }
                        return Array("FROM ghcr.io/owner/product@sha256:old\n".utf8).map(Byte.init(bitPattern:))
                    },
                    list: { input throws(File.Directory.Contents.Error) in throw .pathNotFound(input.directory.path) }
                ),
                pause: { _ in },
                log: { line in self.logged.withLock { $0.append(line) } },
                home: "/home",
                clone: "/clone",
                swift: "/toolchain/usr/bin/swift",
                testing: testing,
                elapsed: {
                    self.clock.withLock { seconds in
                        seconds += 2
                        return .seconds(seconds)
                    }
                }
            )
        }

        func run(_ arguments: [Swift.String], _ directory: Swift.String?) -> Release.Server.Output {
            let line = arguments.filter { !$0.hasPrefix("HOME=") && !$0.hasPrefix("PATH=") && $0 != "env" && $0 != "-i" }.joined(separator: " ")
            let inDeploy = directory == "/home/deploy"
            ran.withLock { $0.append((inDeploy ? "deploy: " : "") + line) }
            places.withLock { $0.append((line, directory)) }
            func ok(_ output: Swift.String = "") -> Release.Server.Output { .init(status: 0, output: output, error: "") }
            let failed = Release.Server.Output(status: 1, output: "", error: "failed")
            switch true {
            case line == "ls /clone.releases":
                let count = listed.withLock { count in
                    count += 1
                    return count
                }
                return queued.withLock { queued in
                    if let arrival, count > arrival.after { queued[arrival.ticket] = queued[arrival.ticket] ?? arrival.process }
                    return ok(queued.keys.sorted().map { "\($0)\n" }.joined())
                }

            case line.hasPrefix("sh -c set -C"):
                guard let ticket = Int(arguments.last?.split(separator: "/").last ?? "") else { return failed }
                return queued.withLock { queued in
                    guard queued[ticket] == nil else { return failed }
                    queued[ticket] = "1"
                    return ok()
                }

            case line.hasPrefix("cat /clone.releases/"):
                return ok(queued.withLock { $0[Int(line.split(separator: "/").last ?? "") ?? 0] } ?? "")

            case line.hasPrefix("kill -0 "):
                let count = killed.withLock { count in
                    count += 1
                    return count
                }
                return count <= departs ? ok() : failed

            case line.hasPrefix("rm -f /clone.releases/"):
                _ = queued.withLock { $0.removeValue(forKey: Int(line.split(separator: "/").last ?? "") ?? 0) }
                return ok()

            case line == "git ls-remote origin refs/heads/main": return ok(head.isEmpty ? "" : head + "\trefs/heads/main\n")
            case line == "git rev-parse HEAD": return ok(inDeploy ? "d1\n" : "c1\n")
            case line == "git rev-parse --short HEAD": return ok("c1\n")
            case line == "git rev-parse origin/main": return ok("c0\n")
            case line == "git rev-parse HEAD^{tree}": return ok("t1\n")
            case line.hasPrefix("docker images --filter"): return ok(kept ? "ghcr.io/owner/product:<none>\nghcr.io/owner/product:c0\n" : "")

            case line.hasSuffix("package update"):
                guard let stale else { return failed }
                return !stale || commands.contains("rm -rf .build/workspace-state.json .build/checkouts Package.resolved") ? ok() : failed

            case line == "git add -- Package.resolved":
                return .init(status: 1, output: "", error: "The following paths are ignored by one of your .gitignore files")

            case line == "git diff --cached --quiet -- Package.resolved":
                return commands.contains("git add --force -- Package.resolved") ? failed : ok()

            case line.hasPrefix("git diff"): return ok()
            case line.hasSuffix("sdk list"): return ok("the-sdk\n")
            case line.hasSuffix("--show-bin-path"): return ok("/bin-path\n")
            case line.hasSuffix("sdk configure --show-configuration the-sdk x86_64-swift-linux-musl"): return ok("sdkRootPath: /sdk\nswiftResourcesPath: /sdk/usr/lib/swift_static\n")

            case line.hasPrefix("curl -fsS -m 30 https://rule.codes/repositories/checks.json"):
                guard let census else { return .init(status: 22, output: "", error: "curl: (22) The requested URL returned error: 502") }
                return ok(census)

            case line.hasPrefix("git merge-base --is-ancestor c0 "):
                return later.contains(Swift.String(line.dropFirst("git merge-base --is-ancestor c0 ".count))) ? ok() : failed

            case line.hasSuffix("swift test --force-resolved-versions"):
                guard passes else { return .init(status: 1, output: "Test a fake test failed\nTest run with 2 tests failed", error: "error: 1 test failed") }
                return ok("Test `PostgreSQL` skipped: POSTGRES_HOST is not set\nTest run with 2 tests passed after 0.1 seconds.\n")

            case line.hasPrefix("docker exec"):
                let count = created.withLock { count in
                    count += 1
                    return count
                }
                return count > image.creations ? ok() : failed

            case line.hasPrefix("docker port"):
                return image.published ? ok("127.0.0.1:4000\n[::1]:4000\n") : .init(status: 1, output: "", error: "no public port '8080/tcp' published\n")

            case line.hasPrefix("docker inspect --format {{.State.Running}}"): return ok(image.running ? "true\n" : "false\n")
            case line.hasPrefix("docker logs"): return .init(status: 0, output: "", error: "Fatal error: the stack ended\n")

            case line.hasPrefix("curl --silent --max-time 30 http://127.0.0.1:4000"): return ok(image.map)

            case line.hasPrefix("curl") && line.contains("--write-out"):
                let path = Swift.String((arguments.last ?? "").dropFirst("http://127.0.0.1:4000".count))
                return ok(image.answers[path] ?? "200")

            case line.hasPrefix("curl") && line.contains("http://127.0.0.1:4000"):
                let count = asked.withLock { count in
                    count += 1
                    return count
                }
                return image.running && count > image.waits ? ok() : failed

            case line.hasPrefix("docker inspect"): return ok("ghcr.io/owner/product@sha256:new\n")
            case line.hasPrefix("docker images"): return ok((1...5).map { "ghcr.io/owner/product:\($0)" }.joined(separator: "\n"))
            case line.hasPrefix("./deploy.sh"): return deploys ? ok() : failed
            case line == "clever status": return ok(runs ? "Commit: d1 (running)" : "Commit: d0")

            case line.hasPrefix("curl"):
                let count = checked.withLock { count in
                    count += 1
                    return count
                }
                return healthy && count > refusals ? ok() : failed

            default: return ok()
            }
        }

        var commands: [Swift.String] { ran.withLock { $0 } }

        var steps: [Swift.String] { commands.filter { !$0.contains("/clone.releases") } }

        var logs: [Swift.String] { logged.withLock { $0 } }

        func directory(of prefix: Swift.String) -> Swift.String?? {
            places.withLock { $0.first { $0.line.hasPrefix(prefix) }.map(\.directory) }
        }
    }

    @Suite
    struct `Release.Server Tests` {
        @Test
        func `a healthy release ships its resolution, pushes it to main, and keeps three images`() async throws {
            let stand = Stand()
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome == Release.Server.Outcome(commit: "c1", image: "ghcr.io/owner/product@sha256:new", previous: "ghcr.io/owner/product@sha256:old", recorded: true))
            let commands = stand.commands
            #expect(!commands.contains { $0.hasPrefix("git clone") })
            #expect(commands.contains { $0.hasPrefix("git commit --quiet -m Resolve every dependency") })
            #expect(commands.contains("/toolchain/usr/bin/swift build -c release --swift-sdk x86_64-swift-linux-musl --product product --force-resolved-versions"))
            #expect(commands.contains { $0.hasPrefix("/toolchain/usr/bin/llvm-objcopy --strip-debug /bin-path/product /clone/.build/image/product") })
            #expect(commands.contains("cp /sdk/usr/libexec/swift/linux-static/swift-backtrace-static /clone/.build/image/swift-backtrace-static"))
            #expect(commands.contains("deploy: ./deploy.sh ghcr.io/owner/product@sha256:new"))
            #expect(commands.contains("git push --quiet origin c1:refs/heads/main"))
            #expect(commands.filter { $0.hasPrefix("docker rmi") } == ["docker rmi ghcr.io/owner/product:4", "docker rmi ghcr.io/owner/product:5"])
        }

        @Test
        func `a product whose test fails on the resolved pins stops the release before the image`() async {
            let stand = Stand(passes: false)
            await #expect(throws: Release.Server.Failure.self) { try await stand.release.run(stand.driver) }
            let commands = stand.commands
            #expect(commands.contains("/toolchain/usr/bin/swift test --force-resolved-versions"))
            #expect(!commands.contains { $0.contains("objcopy") || $0.hasPrefix("docker build") || $0.hasPrefix("docker push") || $0.contains("deploy.sh") })
        }

        @Test
        func `a product whose tests pass on the resolved pins builds those same pins and logs what it ran and skipped`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            let commands = stand.commands
            let update = try #require(commands.firstIndex { $0.hasSuffix("package update") })
            let committed = try #require(commands.firstIndex { $0.hasPrefix("git commit --quiet -m Resolve every dependency") })
            let tested = try #require(commands.firstIndex(of: "/toolchain/usr/bin/swift test --force-resolved-versions"))
            let built = try #require(commands.firstIndex { $0.contains(" build -c release ") && $0.hasSuffix("--force-resolved-versions") })
            let imaged = try #require(commands.firstIndex { $0.hasPrefix("docker build") })
            #expect(update < committed && committed < built && built < tested && tested < imaged)
            #expect(!commands[(committed + 1)...].contains { $0.hasSuffix("package update") || $0.hasPrefix("git commit") || $0.hasPrefix("git checkout") })
            #expect(stand.directory(of: "/toolchain/usr/bin/swift test") == .some("/clone"))
            #expect(stand.logs.contains("tests: Test `PostgreSQL` skipped: POSTGRES_HOST is not set"))
            #expect(stand.logs.contains("tests: Test run with 2 tests passed after 0.1 seconds."))
        }

        @Test
        func `without a result in census the tests run once, after the Linux build, in its build folder`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            let commands = stand.commands
            let asked = try #require(commands.firstIndex(of: "curl -fsS -m 30 https://rule.codes/repositories/checks.json?repository=owner/product&kind=linux"))
            let built = try #require(commands.firstIndex { $0.contains(" build -c release ") && $0.contains("--product") })
            let tested = try #require(commands.firstIndex { $0.contains(" test ") })
            #expect(asked < built && built < tested)
            #expect(commands.filter { $0.contains(" test ") }.count == 1)
            #expect(!commands.contains { $0.contains("--scratch-path") })
            #expect(stand.logs.contains("tests: census holds no linux result of c0 or a later head of main; they run once, after the build"))
        }

        @Test
        func `a green check in census of the fetched head builds once and runs no tests`() async throws {
            let stand = Stand(census: #"{"checks":[{"repository":"owner/product","head":"c0","kind":"linux","state":"green","detail":"its tests pass","run":"https://example.com/runs/1"}]}"#)
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            let commands = stand.commands
            #expect(commands.filter { $0.contains(" build -c release ") && $0.contains("--product") }.count == 1)
            #expect(!commands.contains { $0.contains(" test ") })
            #expect(commands.contains { $0.hasPrefix("docker build") })
            #expect(stand.logs.contains("tests: census's linux check of c0 is green (https://example.com/runs/1); they are not run again"))
        }

        @Test
        func `a green check in census of a later head of main stands for the fetched head`() async throws {
            let stand = Stand(census: #"{"checks":[{"head":"c5","kind":"linux","state":"green","run":"r"}]}"#, later: ["c5"])
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.contains("git merge-base --is-ancestor c0 c5"))
            #expect(!stand.commands.contains { $0.contains(" test ") })
        }

        @Test
        func `a check in census of a head that is not the fetched one or after it does not count, and the tests run`() async throws {
            let stand = Stand(census: #"{"checks":[{"head":"b9","kind":"linux","state":"green","run":"r"}]}"#)
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.filter { $0.contains(" test ") }.count == 1)
        }

        @Test
        func `a red check in census of the fetched head stops the release before anything is built`() async {
            let stand = Stand(census: #"{"checks":[{"head":"c0","kind":"linux","state":"red","detail":"a test failed"}]}"#)
            await #expect(throws: Release.Server.Failure.untested("census's linux check of c0 is red; nothing was built:\na test failed")) {
                try await stand.release.run(stand.driver)
            }
            #expect(!stand.commands.contains { $0.contains(" build ") || $0.contains(" test ") || $0.hasPrefix("docker build") || $0.hasPrefix("docker push") || $0.contains("deploy.sh") })
        }

        @Test
        func `a check in census that is excepted, of another kind or unreadable is no result`() {
            let none: (Swift.String) -> Bool = { _ in false }
            #expect(Release.Server.Census.answer(#"{"checks":[{"head":"c0","kind":"linux","state":"excepted"}]}"#, at: "c0", later: none) == nil)
            #expect(Release.Server.Census.answer(#"{"checks":[{"head":"c0","kind":"macos","state":"green"}]}"#, at: "c0", later: none) == nil)
            #expect(Release.Server.Census.answer("<html>", at: "c0", later: none) == nil)
            #expect(Release.Server.Census.answer(#"{"checks":[]}"#, at: "c0", later: none) == nil)
            #expect(Release.Server.Census.answer(#"{"checks":[{"head":"c0","kind":"linux","state":"green","run":"r"}]}"#, at: "", later: none) == nil)
        }

        @Test
        func `census names a GitHub remote by its owner and name, and holds no other remote`() {
            #expect(Release.Server.Census.repository(of: "https://github.com/rule-works/delivery.git") == "rule-works/delivery")
            #expect(Release.Server.Census.repository(of: "https://github.com/rule-codes/identity") == "rule-codes/identity")
            #expect(Release.Server.Census.repository(of: "git@github.com:rule-works/rule-codes-host.git") == "rule-works/rule-codes-host")
            #expect(Release.Server.Census.repository(of: "https://example.com/product.git") == nil)
            #expect(Release.Server.Census.repository(of: "https://github.com/owner") == nil)
        }

        @Test
        func `a release logs the seconds each step took, and the seconds of the whole`() async throws {
            let stand = Stand(values: .values, image: .init(answers: ["/unserved": "404"]))
            _ = try await stand.release.run(stand.driver)
            let times = stand.logs.filter { $0.hasPrefix("time: ") }
            for step in ["the fetch", "the update", "the Linux build", "the tests", "the build, the tests and the image", "the check", "the push", "the deployment", "the release"] {
                #expect(times.contains { $0.hasPrefix("time: \(step) took ") && $0.contains(" s") }, "\(step)")
            }
            #expect(times.contains("time: the fetch took 2 s"))
        }

        @Test
        func `an image built from this tree is checked, pushed and deployed without a second build or test`() async throws {
            let stand = Stand(kept: true)
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            let commands = stand.commands
            #expect(commands.contains("docker images --filter label=release.tree=t1 --format {{.Repository}}:{{.Tag}} ghcr.io/owner/product"))
            #expect(!commands.contains { $0.contains(" build ") || $0.contains(" test ") || $0.contains("objcopy") || $0.hasPrefix("docker build") })
            #expect(commands.contains("docker push --quiet ghcr.io/owner/product:c0"))
            #expect(commands.contains("deploy: ./deploy.sh ghcr.io/owner/product@sha256:new"))
        }

        @Test
        func `a fresh image is labelled with the tree it was built from`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.contains { $0.hasPrefix("docker build") && $0.contains("--label release.tree=t1 -t ghcr.io/owner/product:c1 .") })
        }

        @Test
        func `the tests run on this machine in the package's folder, with no container and without asking Docker for memory`() async throws {
            let stand = Stand(folder: "rule-codes-host")
            _ = try await stand.release.run(stand.driver)
            #expect(stand.directory(of: "/toolchain/usr/bin/swift test") == .some("/clone/rule-codes-host"))
            #expect(!stand.commands.contains { $0.hasPrefix("docker run --rm") || $0.hasPrefix("docker info") })
        }

        @Test
        func `the tests see the driver's user and test database, which the build steps do not`() async throws {
            let stand = Stand(testing: ["USER=coen", "POSTGRES_HOST=localhost"])
            _ = try await stand.release.run(stand.driver)
            let commands = stand.commands
            #expect(commands.contains("USER=coen POSTGRES_HOST=localhost /toolchain/usr/bin/swift test --force-resolved-versions"))
            #expect(!commands.contains { $0.contains("USER=") && !$0.hasSuffix("swift test --force-resolved-versions") })
        }

        @Test
        func `a resolution main has never held is staged and committed, though .gitignore names it`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            let commands = stand.commands
            let added = try #require(commands.firstIndex(of: "git add --force -- Package.resolved"))
            let committed = try #require(commands.firstIndex { $0.hasPrefix("git commit --quiet -m Resolve every dependency") })
            #expect(added < committed)
        }

        @Test
        func `an unhealthy release stays deployed, is never put back, and its resolution never reaches main`() async throws {
            let stand = Stand(healthy: false)
            await #expect(throws: Release.Server.Failure.unhealthy(image: "ghcr.io/owner/product@sha256:new", previous: "ghcr.io/owner/product@sha256:old")) {
                try await stand.release.run(stand.driver)
            }
            let commands = stand.commands
            #expect(commands.filter { $0.contains("deploy.sh") }.count == 1)
            #expect(!commands.contains { $0.hasPrefix("git push") })
        }

        @Test
        func `a deploy command that fails while Clever runs the deployment healthily is kept`() async throws {
            let stand = Stand(deploys: false)
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            #expect(stand.commands.contains("deploy: clever status"))
        }

        @Test
        func `a health address that answers only minutes after the deploy is waited for`() async throws {
            let stand = Stand(refusals: 5)
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            #expect(stand.commands.filter { $0.hasPrefix("curl") && $0.contains("https://example.com/health") }.count == 6)
        }

        @Test
        func `a deployment Clever never runs fails the release`() async throws {
            let stand = Stand(deploys: false, runs: false)
            await #expect(throws: Release.Server.Failure.self) { try await stand.release.run(stand.driver) }
            #expect(stand.commands.filter { $0 == "deploy: clever status" }.count > Release.Server.attempts)
        }

        @Test
        func `an image that fails the product's check is neither pushed nor deployed`() async throws {
            let stand = Stand(values: .values)
            await #expect(throws: Release.Server.Failure.self) { try await stand.release.run(stand.driver) }
            #expect(!stand.commands.contains { $0.hasPrefix("docker push") || $0.contains("deploy.sh") })
        }

        @Test
        func `a package in a folder of its repository is resolved, built, imaged and checked there`() async throws {
            let stand = Stand(folder: "server", values: .values, image: .init(answers: ["/unserved": "404"]))
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            for prefix in [
                "/toolchain/usr/bin/swift package update", "git add --force -- Package.resolved", "git diff --cached --quiet -- Package.resolved",
                "git commit --quiet -m Resolve every dependency", "/toolchain/usr/bin/swift build -c release --swift-sdk x86_64-swift-linux-musl --product product",
                "/toolchain/usr/bin/swift build -c release --swift-sdk x86_64-swift-linux-musl --show-bin-path", "docker build",
            ] {
                #expect(stand.directory(of: prefix) == .some("/clone/server"), "\(prefix)")
            }
            for prefix in ["git fetch", "git checkout", "git rev-parse HEAD", "git push"] {
                #expect(stand.directory(of: prefix) == .some("/clone"), "\(prefix)")
            }
            #expect(stand.commands.contains { $0.hasPrefix("/toolchain/usr/bin/llvm-objcopy --strip-debug /bin-path/product /clone/server/.build/image/product") })
        }

        @Test
        func `an update that fails on the clone's saved workspace state, checkouts or pins runs once more without them`() async throws {
            let stand = Stand(stale: true)
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.filter { $0.hasSuffix("package update") }.count == 2)
            #expect(stand.directory(of: "rm -rf .build/workspace-state.json .build/checkouts Package.resolved") == .some("/clone"))
            let plain = Stand()
            _ = try await plain.release.run(plain.driver)
            #expect(!plain.commands.contains("rm -rf .build/workspace-state.json .build/checkouts Package.resolved"))
        }

        @Test
        func `an update that fails twice builds nothing`() async {
            let stand = Stand(stale: nil)
            await #expect(throws: Release.Server.Failure.self) { try await stand.release.run(stand.driver) }
            #expect(!stand.commands.contains { $0.contains(" build ") })
        }

        @Test
        func `a package at the repository's root is resolved, built and imaged at the clone's root`() async throws {
            let stand = Stand()
            _ = try await stand.release.run(stand.driver)
            for prefix in ["/toolchain/usr/bin/swift package update", "git add --force -- Package.resolved", "docker build"] {
                #expect(stand.directory(of: prefix) == .some("/clone"), "\(prefix)")
            }
        }

        @Test
        func `a failed build's report names the compiler's errors, though its warnings came after them`() {
            let warnings = Swift.Array(repeating: "warning: caching needs explicit modules", count: 30).joined(separator: "\n")
            let output = Release.Server.Output(status: 1, output: "a.swift:3:1: error: no such module 'X'\n[9 / 10] Compiling", error: warnings + "\nerror: Build failed")
            let report = Release.Server.tail(output)
            #expect(report.hasPrefix("a.swift:3:1: error: no such module 'X'\nerror: Build failed"))
            #expect(report.split(separator: "\n").filter { $0 == "error: Build failed" }.count == 1)
        }

        @Test
        func `a failed test run's report names the failing test, though the build's progress came after it`() {
            let progress = Swift.Array(repeating: "[2746 / 2747] Rule Codes Host Tests-test-runner", count: 30).joined(separator: "\n")
            let failed = "\u{2718} Test \"a pass logs\" recorded an issue at A Tests.swift:114:9: Expectation failed"
            let report = Release.Server.tail(Release.Server.Output(status: 1, output: failed, error: progress))
            #expect(report.hasPrefix(failed))
        }

        @Test
        func `a failed test run on macOS, whose lines start with another mark than Linux's, still names the failing test`() {
            let progress = Swift.Array(repeating: "[2746 / 2747] Rule Codes Host Tests-test-runner", count: 30).joined(separator: "\n")
            let issue = "\u{100884}  Test \"a pass logs\" recorded an issue at A Tests.swift:114:9: Expectation failed"
            let failed = "\u{100884}  Test \"a pass logs\" failed after 0.004 seconds with 1 issue."
            let report = Release.Server.tail(Release.Server.Output(status: 1, output: issue + "\n" + failed, error: progress))
            #expect(report.hasPrefix(issue + "\n" + failed))
        }

        @Test
        func `a report names the exit status, and says a status of 137 is most often a process out of memory`() {
            let killed = Release.Server.tail(Release.Server.Output(status: 137, output: "[11839 / 12763] SQLite", error: ""))
            #expect(killed.hasSuffix("exit status 137: the process was killed, most often because it ran out of memory"))
            #expect(Release.Server.tail(Release.Server.Output(status: 1, output: "", error: "error: x")).hasSuffix("exit status 1"))
        }

        @Test
        func `a release that a newer release follows in the queue ends without building and names it`() async {
            let stand = Stand(queued: [1: "100"], arrival: (after: 1, ticket: 3, process: "300"))
            await #expect(throws: Release.Server.Failure.replaced("the release queued after it as ticket 3, by process 300")) {
                try await stand.release.run(stand.driver)
            }
            #expect(!stand.commands.contains { $0.hasPrefix("git") || $0.contains(" build ") || $0.contains(" test ") })
            #expect(stand.commands.last == "rm -f /clone.releases/2")
        }

        @Test
        func `a release waits for an older release of its product, and runs once that one ends`() async throws {
            let stand = Stand(queued: [1: "100"], departs: 3)
            let outcome = try await stand.release.run(stand.driver)
            #expect(outcome.recorded)
            let commands = stand.commands
            let waited = try #require(commands.lastIndex { $0.hasPrefix("kill -0 100") })
            let fetched = try #require(commands.firstIndex(of: "git fetch --quiet origin"))
            #expect(waited < fetched)
            #expect(commands.filter { $0 == "kill -0 100" }.count == 4)
            #expect(stand.logs.contains("another release of this product runs; this release waits for its turn as ticket 2"))
            #expect(commands.contains("rm -f /clone.releases/1"))
            #expect(commands.last == "rm -f /clone.releases/2")
        }

        @Test
        func `a ticket whose process has ended does not hold the queue`() async throws {
            let stand = Stand(queued: [1: "100"], departs: 0)
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.contains("rm -f /clone.releases/1"))
            #expect(!stand.logs.contains { $0.contains("waits for its turn") })
        }

        @Test
        func `a release that a newer release joins while it resolves ends before it builds`() async {
            let stand = Stand(arrival: (after: 2, ticket: 5, process: "500"))
            await #expect(throws: Release.Server.Failure.replaced("the release queued after it as ticket 5, by process 500")) {
                try await stand.release.run(stand.driver)
            }
            #expect(stand.commands.contains { $0.hasSuffix("package update") })
            #expect(!stand.commands.contains { $0.contains(" build ") || $0.contains(" test ") || $0.hasPrefix("docker push") })
        }

        @Test
        func `a release that finds a newer head on main before it builds ends and names that head`() async {
            let stand = Stand(head: "c9")
            await #expect(throws: Release.Server.Failure.replaced("the release of main's newer head c9")) {
                try await stand.release.run(stand.driver)
            }
            #expect(!stand.commands.contains { $0.contains(" build ") || $0.contains(" test ") || $0.hasPrefix("docker") })
            #expect(stand.commands.last == "rm -f /clone.releases/1")
        }

        @Test
        func `a release whose head is still main's goes on to build`() async throws {
            let stand = Stand(head: "c0")
            _ = try await stand.release.run(stand.driver)
            #expect(stand.commands.contains { $0.contains(" build -c release ") })
        }

        @Test
        func `a toolchain found on the path strips with the llvm-objcopy on the path`() async throws {
            #expect(Release.Server.objcopy(beside: "swift") == "llvm-objcopy")
            #expect(Release.Server.objcopy(beside: "/usr/bin/swift") == "/usr/bin/llvm-objcopy")
        }
    }
#endif
