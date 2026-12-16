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

        public static let label = "release.tree"

        public func run(_ driver: Driver) async throws(Failure) -> Outcome {
            let queue = Queue.enter(driver)
            defer { queue?.leave(driver) }
            try await queue?.wait(driver)
            return try await release(driver, queue)
        }

        func release(_ driver: Driver, _ queue: Queue?) async throws(Failure) -> Outcome {
            let clone = driver.clone
            let package = folder.isEmpty ? clone : clone + "/" + folder
            let deploy = driver.home + "/" + self.deploy
            func run(_ arguments: [Swift.String], in directory: Swift.String? = clone) -> Output {
                driver.run(arguments, directory)
            }
            let fixed = ["env", "-i", "HOME=\(driver.home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"]
            let swift = fixed + [driver.swift]
            let began = driver.elapsed()
            var mark = began
            func took(_ step: Swift.String) {
                let now = driver.elapsed()
                driver.log("time: \(step) took \(Self.seconds(now - mark)) s")
                mark = now
            }

            if !driver.exists(clone + "/.git") {
                let cloned = run(["git", "clone", "--quiet", repository, clone], in: nil)
                guard cloned.status == 0 else { throw .unfetched(cloned.error) }
            }
            for step in [["git", "fetch", "--quiet", "origin"], ["git", "checkout", "--quiet", "--detach", "origin/main"]] {
                let done = run(step)
                guard done.status == 0 else { throw .unfetched(done.error) }
            }

            let fetched = Self.trimmed(run(["git", "rev-parse", "origin/main"]).output)
            took("the fetch")

            var updated = run(swift + ["package", "update"], in: package)
            if updated.status != 0 {
                _ = run(["rm", "-rf", ".build/workspace-state.json", ".build/checkouts", "Package.resolved"], in: package)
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
            let tree = Self.trimmed(run(["git", "rev-parse", "HEAD^{tree}"]).output)
            let previous = Self.running(driver.read(deploy + "/Dockerfile"))
            driver.log("release \(commit) (running: \(previous ?? "nothing"))")
            took("the update")

            try queue?.replaced(driver)
            if let newer = Self.newer(than: fetched, run(["git", "ls-remote", "origin", "refs/heads/main"]).output) {
                throw .replaced("the release of main's newer head \(newer)")
            }

            let tag: Swift.String
            if let kept = kept(of: tree, driver) {
                tag = kept
                driver.log("\(kept) was built and tested from this tree \(tree); it is not built or tested again")
            } else {
                tag = "\(self.image):\(short)"
                try await build(tag, tree: tree, head: fetched, in: package, driver)
                took("the build, the tests and the image")
            }

            if let check {
                try await check.run(tag, platform: platform, name: "\(product)-\(short)", driver)
                took("the check")
            }

            let pushed = run(["docker", "push", "--quiet", tag])
            guard pushed.status == 0 else { throw .unpushed(pushed.error) }
            let digest = Self.trimmed(run(["docker", "inspect", "--format", "{{index .RepoDigests 0}}", tag]).output)
            guard digest.contains("@sha256:") else { throw .unpushed("no digest for \(tag)") }
            driver.log("image \(digest)")
            took("the push")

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

            took("the deployment")

            let main = Self.trimmed(run(["git", "rev-parse", "origin/main"]).output)
            let recorded = commit == main || run(["git", "push", "--quiet", "origin", "\(commit):refs/heads/main"]).status == 0
            if !recorded {
                driver.log("released, but main moved since: the resolution commit \(short) is not on main; the next release resolves again")
            }

            let images = run(["docker", "images", self.image, "--format", "{{.Repository}}:{{.Tag}}"]).output.split(separator: "\n")
            for old in images.dropFirst(Self.kept) {
                _ = run(["docker", "rmi", Swift.String(old)])
            }
            driver.log("time: the release took \(Self.seconds(driver.elapsed() - began)) s")
            driver.log("released \(commit) as \(digest); before it: \(previous ?? "nothing")")
            return Outcome(commit: commit, image: digest, previous: previous, recorded: recorded)
        }

        static func newer(than fetched: Swift.String, _ listed: Swift.String) -> Swift.String? {
            let head = Swift.String(listed.prefix { $0.isHexDigit })
            return fetched.isEmpty || head.isEmpty || head == fetched ? nil : head
        }

        func kept(of tree: Swift.String, _ driver: Driver) -> Swift.String? {
            guard !tree.isEmpty else { return nil }
            let listed = driver.run(["docker", "images", "--filter", "label=\(Self.label)=\(tree)", "--format", "{{.Repository}}:{{.Tag}}", image], nil)
            return listed.output.split(separator: "\n").lazy.map { Self.trimmed(Swift.String($0)) }.first { !$0.isEmpty && !$0.contains("<none>") }
        }

        func build(_ tag: Swift.String, tree: Swift.String, head: Swift.String, in package: Swift.String, _ driver: Driver) async throws(Failure) {
            func run(_ arguments: [Swift.String]) -> Output { driver.run(arguments, package) }
            let fixed = ["env", "-i", "HOME=\(driver.home)", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"]
            let swift = fixed + [driver.swift]
            let census = tested(at: head, driver)
            if case .red(let checked, let detail) = census {
                throw .untested("census's \(Census.kind) check of \(checked) is red; nothing was built:\n\(detail)")
            }
            if !run(swift + ["sdk", "list"]).output.split(separator: "\n").contains(Substring(toolchain.sdk)) {
                let installed = run(swift + ["sdk", "install", toolchain.bundle, "--checksum", toolchain.checksum])
                guard installed.status == 0 else { throw .unbuilt(installed.error) }
            }
            let release = ["build", "-c", "release", "--swift-sdk", toolchain.triple]
            let building = swift + release + ["--product", product, "--force-resolved-versions"]
            let (built, compiling) = await Self.timed(driver) { driver.run(building, package) }
            driver.log("time: the Linux build took \(Self.seconds(compiling)) s")
            guard built.status == 0 else { throw .unbuilt(Self.tail(built)) }
            if case .green(let checked, let at) = census {
                driver.log("tests: census's \(Census.kind) check of \(checked) is green (\(at)); they are not run again")
            } else {
                driver.log("tests: census holds no \(Census.kind) result of \(head) or a later head of main; they run once, after the build")
                let testing = fixed + driver.testing + [driver.swift, "test", "--force-resolved-versions"]
                let (tested, examining) = await Self.timed(driver) { driver.run(testing, package) }
                driver.log("time: the tests took \(Self.seconds(examining)) s, after the Linux build")
                guard tested.status == 0 else { throw .untested(Self.tail(tested)) }
                for line in Self.summary(tested) { driver.log("tests: " + line) }
                driver.log("tested these pins on this machine with Swift \(toolchain.version): they are the ones built and shipped")
            }

            let bin = Self.trimmed(run(swift + release + ["--show-bin-path"]).output)
            let image = package + "/.build/image"
            let objcopy = Self.objcopy(beside: driver.swift)
            let configured = run(swift + ["sdk", "configure", "--show-configuration", toolchain.sdk, toolchain.triple])
            guard let root = Self.root(configured.output) else { throw .unbuilt("the SDK \(toolchain.sdk) names no root: \(configured.error)") }
            let backtracer = [root + "/usr/libexec/swift/linux-static/" + Self.backtracer, "\(image)/\(Self.backtracer)"]
            for step in [["mkdir", "-p", image], [objcopy, "--strip-debug", "\(bin)/\(product)", "\(image)/\(product)"], ["cp"] + backtracer] {
                let done = run(step)
                guard done.status == 0 else { throw .unbuilt(done.error) }
            }
            var imaging = ["docker", "build", "--quiet", "--platform", platform, "--build-context", "binary=.build/image"]
            if !tree.isEmpty { imaging += ["--label", "\(Self.label)=\(tree)"] }
            let imaged = run(imaging + ["-t", tag, "."])
            guard imaged.status == 0 else { throw .unbuilt(Self.tail(imaged)) }
        }

        func tested(at head: Swift.String, _ driver: Driver) -> Census? {
            guard let repository = Census.repository(of: repository) else { return nil }
            let listed = driver.run(Census.question(repository), nil)
            guard listed.status == 0 else { return nil }
            return Census.answer(listed.output, at: head) { checked in
                driver.run(["git", "merge-base", "--is-ancestor", head, checked], driver.clone).status == 0
            }
        }

        @concurrent
        static func timed(_ driver: Driver, _ work: @Sendable () -> Output) async -> (Output, Swift.Duration) {
            let from = driver.elapsed()
            let output = work()
            return (output, driver.elapsed() - from)
        }

        static func seconds(_ duration: Swift.Duration) -> Int64 { duration.components.seconds }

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

        public static let backtracer = "swift-backtrace-static"

        static func root(_ configuration: Swift.String) -> Swift.String? {
            let prefix = "sdkRootPath: "
            return configuration.split(separator: "\n").first { $0.hasPrefix(prefix) }.map { trimmed(Swift.String($0.dropFirst(prefix.count))) }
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
            let errors = lines.filter { ($0.contains("error:") || $0.hasPrefix("✘") || $0.contains(" recorded an issue ") || $0.contains(" failed after ")) && seen.insert($0).inserted }.prefix(40)
            let last = lines.suffix(20).filter { !seen.contains($0) }
            let status =
                output.status == 137
                ? "exit status 137: the process was killed, most often because it ran out of memory"
                : "exit status \(output.status)"
            return (errors + last + [Substring(status)]).joined(separator: "\n")
        }
    }
#endif
