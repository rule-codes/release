#if Server
    extension Release {
        /// One server product's release: what it builds, where its image and deployment go, and how it is checked.
        ///
        /// A release ships the latest `main` of every dependency. It resolves afresh in a clone of the product, commits
        /// the resolution, builds a static Linux binary, builds and checks an image, pushes it by digest, deploys that
        /// digest, and waits for the health address. Only a healthy release pushes its resolution to `main`. A release
        /// that fails after it deployed is never put back: the new version has already migrated the database, and the way
        /// back is the backup taken before the release, with the image before it.
        ///
        /// These are the product's own facts. Where the release runs, its clone and the installed `swift`, are the
        /// machine's, and reach `run(_:)` through its `Driver`.
        public struct Server: Sendable, Equatable {
            /// The executable product, which is also the binary's name in the image.
            public let product: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a git remote's URL, which git clones from, not a GitHub slug; any host that serves git is allowed.
            /// The product's git remote.
            public let repository: Swift.String

            /// The image's name without a tag, such as `ghcr.io/owner/product`.
            public let image: Swift.String

            /// The deployment folder, relative to the home folder: a git repository whose `deploy.sh` deploys an image
            /// named by its digest and records it in its `Dockerfile`, and whose `clever status` names the commit that
            /// runs.
            public let deploy: Swift.String

            /// The address that answers 200 when the deployed server is ready.
            public let health: Swift.String

            /// The Swift toolchain and the static Linux SDK the binary is built with.
            public let toolchain: Toolchain

            /// The platform the image is built for.
            public let platform: Swift.String

            // swift-linter:disable:next raw concept
            // REASON: a path inside a repository, written with / on every platform, not a folder on this machine.
            /// The folder of the server's package inside the repository, relative to its root; empty when the package is
            /// the repository's root. The build, the resolution a release commits and the image are that package's.
            public let folder: Swift.String

            /// The check of the image before it is pushed, or nil for a server that gives none.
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
        /// How often, and how far apart in seconds, a release asks Clever which commit runs and checks the health address,
        /// after its deploy command failed or the health address did not answer at once.
        public static let attempts = 60
        public static let interval = 10

        /// How many of the product's images stay on the machine: the one running and two to look back at.
        public static let kept = 3

        /// Releases the latest `main` with the latest `main` of every dependency.
        public func run(_ driver: Driver) async throws(Failure) -> Outcome {
            let clone = driver.clone
            let package = folder.isEmpty ? clone : clone + "/" + folder
            let deploy = driver.home + "/" + self.deploy
            func run(_ arguments: [Swift.String], in directory: Swift.String? = clone) -> Output {
                driver.run(arguments, directory)
            }
            // WHY: SwiftPM keys its manifest cache on the whole environment, so a fixed one lets every release reuse it.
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
                // WHY: SwiftPM checks the manifest against the revisions its saved workspace state and the committed
                // pins hold before it fetches newer ones, so a trait that a dependency gained since the last release
                // fails the update. An update takes every dependency to its latest, so neither holds anything it needs.
                _ = run(["rm", "-f", ".build/workspace-state.json", "Package.resolved"], in: package)
                updated = run(swift + ["package", "update"], in: package)
            }
            guard updated.status == 0 else { throw .unresolved(updated.error) }
            // WHY: a product whose main has never held a resolution gets an untracked file, which `git diff` without
            // `--cached` does not see; staging it first lets the first release commit it too. Every product's
            // `.gitignore` names `Package.resolved`, and this pin file is the one a release commits, so it is forced.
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

            // WHY: the deploy command can fail on its own, for instance when it loses Clever's log stream, while the
            // deployment goes on, and a first deployment to a new domain answers only once its certificate is issued,
            // minutes later; so before calling the release failed, wait for Clever to run the commit deploy.sh made and
            // for the health address to answer.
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

        func healthy(_ run: ([Swift.String], Swift.String?) -> Output) -> Bool {
            run(["curl", "-fsS", "-o", "/dev/null", "-m", "30", health], nil).status == 0
        }

        /// The image a deployment's Dockerfile names.
        static func running(_ dockerfile: Swift.String?) -> Swift.String? {
            dockerfile?.split(separator: "\n").first { $0.hasPrefix("FROM ") }.map { Swift.String($0.dropFirst(5)) }
        }

        /// The `llvm-objcopy` beside a toolchain's `swift`, or the one on the path when `swift` is found there.
        static func objcopy(beside swift: Swift.String) -> Swift.String {
            guard let slash = swift.lastIndex(of: "/") else { return "llvm-objcopy" }
            return swift[...slash] + "llvm-objcopy"
        }

        /// The commit `clever status` says runs.
        static func commit(running status: Swift.String) -> Swift.String? {
            guard let range = status.firstRange(of: "Commit: ") else { return nil }
            return Swift.String(status[range.upperBound...].prefix { $0.isHexDigit })
        }

        /// A command's text without the white space around it.
        static func trimmed(_ text: Swift.String) -> Swift.String {
            Swift.String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
        }

        /// What a failed command wrote that says why: every line naming an error, from either stream, then the last
        /// lines it wrote. A compiler writes its errors to standard output and its warnings to standard error, so the
        /// last lines alone can be all warnings.
        static func tail(_ output: Output) -> Swift.String {
            let lines = (output.output.split(separator: "\n") + output.error.split(separator: "\n"))
            var seen = Swift.Set<Substring>()
            let errors = lines.filter { $0.contains("error:") && seen.insert($0).inserted }.prefix(40)
            let last = lines.suffix(20).filter { !seen.contains($0) }
            return (errors + last).joined(separator: "\n")
        }
    }
#endif
