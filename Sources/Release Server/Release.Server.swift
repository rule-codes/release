#if Server
    extension Release {
        public struct Server: Sendable, Equatable {
            public let product: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a git remote's URL, which git clones from, not a GitHub slug; any host that serves git is allowed.
            public let repository: Swift.String

            public let image: Swift.String

            public let deploy: Swift.String

            public let health: Swift.String

            public let toolchain: Toolchain

            public let platform: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a path inside a repository, written with / on every platform, not a folder on this machine.
            public let folder: Swift.String

            public let check: Check?

            public init(
                product: Swift.String,
                // swift-linter:disable:next raw concept
                // REASON: a git remote's URL, which git clones from, not a GitHub slug; any host that serves git is allowed.
                repository: Swift.String,
                image: Swift.String,
                deploy: Swift.String,
                health: Swift.String,
                toolchain: Toolchain,
                platform: Swift.String = "linux/amd64",
                // swift-linter:disable:next raw concept
                // REASON: a path inside a repository, written with / on every platform, not a folder on this machine.
                folder: Swift.String = "",
                check: Check? = nil
            ) {
                self.product = product
                self.repository = repository
                self.image = image
                self.deploy = deploy
                self.health = health
                self.toolchain = toolchain
                self.platform = platform
                self.folder = folder
                self.check = check
            }
        }
    }

    extension Release.Server {
        public static let attempts = 60
        public static let interval = 10

        public static let kept = 3

        public func run(_ driver: Driver) async throws(Failure) -> Outcome {
            let clone = driver.clone
            let package = folder.isEmpty ? clone : clone + "/" + folder
            let deploy = driver.home + "/" + self.deploy
            func run(_ arguments: [Swift.String], in directory: Swift.String? = clone) -> Output {
                driver.run(arguments, directory)
            }
            let fixed = ["env", "-i", "HOME=\(driver.home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"]
            let swift = fixed + [driver.swift]

            if !driver.exists(clone + "/.git") {
                let cloned = run(["git", "clone", "--quiet", repository, clone], in: nil)
                guard cloned.status == 0 else { throw .unfetched(cloned.error) }
            }
            for step in [["git", "fetch", "--quiet", "origin"], ["git", "checkout", "--quiet", "--detach", "origin/main"]] {
                let done = run(step)
                guard done.status == 0 else { throw .unfetched(done.error) }
            }

            var updated = run(swift + ["package", "update"], in: package)
            if updated.status != 0 {
                _ = run(["rm", "-f", ".build/workspace-state.json", "Package.resolved"], in: package)
                updated = run(swift + ["package", "update"], in: package)
            }
            guard updated.status == 0 else { throw .unresolved(updated.error) }
            let staged = run(["git", "add", "--force", "--", "Package.resolved"], in: package)
            guard staged.status == 0 else { throw .unresolved(staged.error) }
            if run(["git", "diff", "--cached", "--quiet", "--", "Package.resolved"], in: package).status != 0 {
                let committed = run(["git", "commit", "--quiet", "-m", "Resolve every dependency to its latest for the release", "--", "Package.resolved"], in: package)
                guard committed.status == 0 else { throw .unresolved(committed.error) }
            }
            let commit = Self.trimmed(run(["git", "rev-parse", "HEAD"]).output)
            let short = Self.trimmed(run(["git", "rev-parse", "--short", "HEAD"]).output)
            let previous = Self.running(driver.read(deploy + "/Dockerfile"))
            driver.log("release \(commit) (running: \(previous ?? "nothing"))")

            if !run(swift + ["sdk", "list"]).output.split(separator: "\n").contains(Substring(toolchain.sdk)) {
                let installed = run(swift + ["sdk", "install", toolchain.bundle, "--checksum", toolchain.checksum])
                guard installed.status == 0 else { throw .unbuilt(installed.error) }
            }
            let release = ["build", "-c", "release", "--swift-sdk", toolchain.triple]
            let built = run(swift + release + ["--product", product, "--force-resolved-versions"], in: package)
            guard built.status == 0 else { throw .unbuilt(Self.tail(built)) }

            let memory = Self.trimmed(run(["docker", "info", "--format", "{{.MemTotal}}"]).output)
            let tested = run(tests(of: clone, jobs: Self.jobs(memory: memory)), in: package)
            guard tested.status == 0 else { throw .untested(Self.tail(tested)) }
            for line in Self.summary(tested) { driver.log("tests: " + line) }
            driver.log("tested \(commit) with \(toolchain.image): these pins are the ones built and shipped")

            let bin = Self.trimmed(run(swift + release + ["--show-bin-path"], in: package).output)
            let image = package + "/.build/image"
            let objcopy = Self.objcopy(beside: driver.swift)
            for step in [["mkdir", "-p", image], [objcopy, "--strip-all", "\(bin)/\(product)", "\(image)/\(product)"]] {
                let done = run(step)
                guard done.status == 0 else { throw .unbuilt(done.error) }
            }
            let tag = "\(self.image):\(short)"
            let imaged = run(["docker", "build", "--quiet", "--platform", platform, "--build-context", "binary=.build/image", "-t", tag, "."], in: package)
            guard imaged.status == 0 else { throw .unbuilt(Self.tail(imaged)) }

            if let check {
                try await check.run(tag, platform: platform, name: "\(product)-\(short)", driver)
            }

            let pushed = run(["docker", "push", "--quiet", tag])
            guard pushed.status == 0 else { throw .unpushed(pushed.error) }
            let digest = Self.trimmed(run(["docker", "inspect", "--format", "{{index .RepoDigests 0}}", tag]).output)
            guard digest.contains("@sha256:") else { throw .unpushed("no digest for \(tag)") }
            driver.log("image \(digest)")

            let deployed = run(["./deploy.sh", digest], in: deploy).status == 0
            if !(deployed && healthy(run)) {
                let wanted = Self.trimmed(run(["git", "rev-parse", "HEAD"], in: deploy).output)
                func ready() -> Bool {
                    Self.commit(running: run(["clever", "status"], in: deploy).output) == wanted && healthy(run)
                }
                var tries = 0
                var answered = ready()
                while !answered, tries < Self.attempts {
                    tries += 1
                    await driver.pause(Self.interval)
                    answered = ready()
                }
                guard answered else { throw .unhealthy(image: digest, previous: previous) }
                driver.log("Clever runs \(wanted) and \(health) answers after \(tries) waits; keeping it")
            }

            let main = Self.trimmed(run(["git", "rev-parse", "origin/main"]).output)
            let recorded = commit == main || run(["git", "push", "--quiet", "origin", "\(commit):refs/heads/main"]).status == 0
            if !recorded {
                driver.log("released, but main moved since: the resolution commit \(short) is not on main; the next release resolves again")
            }

            let images = run(["docker", "images", self.image, "--format", "{{.Repository}}:{{.Tag}}"]).output.split(separator: "\n")
            for old in images.dropFirst(Self.kept) {
                _ = run(["docker", "rmi", Swift.String(old)])
            }
            driver.log("released \(commit) as \(digest); before it: \(previous ?? "nothing")")
            return Outcome(commit: commit, image: digest, previous: previous, recorded: recorded)
        }

        func tests(of clone: Swift.String, jobs: Int) -> [Swift.String] {
            let package = folder.isEmpty ? clone : clone + "/" + folder
            let root = "/" + (clone.split(separator: "/").last.map(Swift.String.init) ?? product)
            let workdir = folder.isEmpty ? root : root + "/" + folder
            return [
                "docker", "run", "--rm", "--network", "none",
                "--volume", "\(clone):\(root)", "--volume", "\(package)/.build/repositories:/resolved:ro",
                "--volume", "release-\(product)-tests:/build", "--workdir", workdir, toolchain.image,
                "sh", "-c", Self.offline(jobs: jobs),
            ]
        }

        static func offline(jobs: Int) -> Swift.String {
            "rm -rf /build/repositories && cp -R /resolved /build/repositories && exec swift test --force-resolved-versions --scratch-path /build --jobs \(jobs)"
        }

        static func jobs(memory: Swift.String) -> Int {
            guard let bytes = Int(memory), bytes > 0 else { return 2 }
            return max(1, bytes / (4 << 30))
        }

        static func summary(_ output: Output) -> [Swift.String] {
            (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
                .filter { $0.contains("skipped") || $0.contains("Test run with") || $0.hasPrefix("Executed ") }
                .map { trimmed(Swift.String($0)) }
        }

        func healthy(_ run: ([Swift.String], Swift.String?) -> Output) -> Bool {
            run(["curl", "-fsS", "-o", "/dev/null", "-m", "30", health], nil).status == 0
        }

        static func running(_ dockerfile: Swift.String?) -> Swift.String? {
            dockerfile?.split(separator: "\n").first { $0.hasPrefix("FROM ") }.map { Swift.String($0.dropFirst(5)) }
        }

        static func objcopy(beside swift: Swift.String) -> Swift.String {
            guard let slash = swift.lastIndex(of: "/") else { return "llvm-objcopy" }
            return swift[...slash] + "llvm-objcopy"
        }

        static func commit(running status: Swift.String) -> Swift.String? {
            guard let range = status.firstRange(of: "Commit: ") else { return nil }
            return Swift.String(status[range.upperBound...].prefix { $0.isHexDigit })
        }

        static func trimmed(_ text: Swift.String) -> Swift.String {
            Swift.String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
        }

        static func tail(_ output: Output) -> Swift.String {
            let lines = (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
            var seen = Swift.Set<Substring>()
            let errors = lines.filter { ($0.contains("error:") || $0.hasPrefix("✘")) && seen.insert($0).inserted }.prefix(40)
            let last = lines.suffix(20).filter { !seen.contains($0) }
            let status =
                output.status == 137
                ? "exit status 137: the process was killed, most often because its container ran out of memory"
                : "exit status \(output.status)"
            return (errors + last + [Substring(status)]).joined(separator: "\n")
        }
    }
#endif
