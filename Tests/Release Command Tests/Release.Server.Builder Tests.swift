#if Command
    import Environment
    import File_System
    import File_System_Interface
    import Git
    import Process
    import Synchronization
    import Interface
    import Interface_Test_Support
    import Release_Test_Support
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Builder Tests` {
        static let old = Swift.String(repeating: "a1", count: 20)
        static let new = Swift.String(repeating: "b1", count: 20)

        let tools = Tools()
        let said = Said()

        final class Said: Sendable {
            // SAFETY: a Mutex, not an actor: the log is a synchronous closure.
            let lines = Mutex<[Swift.String]>([])
        }

        func builder(_ act: @escaping @Sendable (Swift.String) -> Void = { _ in }) throws -> Release.Server.Builder {
            .swift(
                try Tools.server(),
                package: tools.folder,
                home: "/home/me",
                swift: "/tools/bin/swift",
                cache: "/cache",
                program: tools.program(act),
                log: { [said] line in said.lines.withLock { $0.append(line) } }
            )
        }

        @Test
        func `an update of some packages starts from the pins main holds, and gives the new ones`() throws {
            tools.answer("sh -c", Tools.output())
            tools.answer("git checkout", Tools.output())
            try tools.write("Package.resolved", Tools.pins(["census": Self.new]))
            #expect(try builder().resolve(only: ["census"]) == [.init(identity: .init(_unchecked: "census"), revision: try .init(Self.new))])
            #expect(tools.ran.first == "git checkout -- Package.resolved")
            #expect(tools.ran.last == "/tools/bin/swift package --cache-path /cache --disable-dependency-cache --skip-update update census")
            tools.answer("git checkout", Tools.output(1, error: "no pins"))
            #expect(throws: Release.Server.Cause("no pins\nexit status 1")) { try builder().resolve(only: ["census"]) }
        }

        @Test
        func `an update waits out a network fault, and one that cannot be resolved starts from nothing`() throws {
            tools.answer("sh -c", Tools.output(1))
            tools.answer("/tools/bin/swift package", Tools.output(1, error: "error: Could not resolve host: github.com"))
            #expect(throws: Release.Server.Cause.self) { try builder().resolve(only: []) }
            #expect(tools.ran.filter { $0.hasPrefix("sleep") } == ["sleep 30", "sleep 60", "sleep 120"])
            #expect(said.lines.withLock { $0 }.first?.hasPrefix("the packages were not fetched side by side") == true)
            tools.answer("/tools/bin/swift package", Tools.output(1, error: "error: unresolvable"))
            try tools.write("Package.resolved", "stale")
            #expect(throws: Release.Server.Cause.self) { try builder().resolve(only: []) }
            #expect(try tools.text("Package.resolved") == nil)
        }

        @Test
        func `a target renamed only in upper and lower case loses its products, and no other does`() throws {
            let stale = [
                ".build/out/Products/Release-linux/WHATWG_MIMESniff.swiftmodule/module",
                ".build/out/Products/Release-linux/WHATWG MIMESniff.o",
                ".build/out/Intermediates.noindex/GeneratedModuleMaps-linux/WHATWG MIMESniff.modulemap",
                ".build/out/Intermediates.noindex/sniff.build/Release-linux/WHATWG MIMESniff-t.build/object.o",
            ]
            let kept = [
                ".build/out/Products/Release-linux/WHATWG Fetch.o",
                ".build/out/Products/Release-linux/WHATWG_Fetch.swiftmodule/module",
                ".build/out/Intermediates.noindex/sniff.build/Release-linux/WHATWG Fetch-t.build/object.o",
                ".build/out/Intermediates.noindex/XCBuildData/data",
                ".build/out/Intermediates.noindex/Sniff-1.build/Release-linux/WHATWG Fetch-t.build/object.o",
                ".build/out/Products/Release-linux/Sniff-1.o",
            ]
            for file in stale + kept { try tools.write(file, "built") }
            tools.answer(
                "/tools/bin/swift package --cache-path /cache --force-resolved-versions dump-pif",
                Tools.output(0, Self.description(["WHATWG Mimesniff": "WHATWG_Mimesniff", "WHATWG Fetch": "WHATWG_Fetch"]))
            )
            #expect(throws: Release.Server.Cause.self) { try builder().build() }
            for file in stale { #expect(try tools.text(file) == nil, "\(file)") }
            for file in kept { #expect(try tools.text(file) == "built", "\(file)") }
            #expect(said.lines.withLock { $0 }.filter { $0.hasPrefix("removed ") }.count == stale.count)
        }

        @Test
        func `a build stops where the packages cannot be described`() throws {
            try tools.write(".build/out/Products/Release-linux/Kept.o", "built")
            tools.answer("/tools/bin/swift package", Tools.output(0, "nothing"))
            let cause = #expect(throws: Release.Server.Cause.self) { try builder().build() }
            #expect(cause?.text.hasPrefix("swift package dump-pif gave no description") == true)
            #expect(try tools.text(".build/out/Products/Release-linux/Kept.o") == "built")
        }

        static func description(_ targets: [Swift.String: Swift.String]) -> Swift.String {
            let objects = targets.sorted { $0.key < $1.key }.map {
                #"{"type":"target","contents":{"name":"\#($0.key)","buildConfigurations":[{"buildSettings":{"PRODUCT_NAME":"$(TARGET_NAME)","PRODUCT_MODULE_NAME":"\#($0.value)"}}]}}"#
            }
            let project = #"{"type":"project","contents":{"projectName":"sniff"}}"#
            return "[\n" + ([project] + objects).joined(separator: ",\n") + "\n]\n"
        }

        @Test
        func `a build installs its SDK once, and gathers the stripped binary, the backtracer and the resources`() throws {
            let sdk = try tools.path("sdk")
            try tools.write("sdk/usr/libexec/swift/linux-static/swift-backtrace-static", "backtracer")
            try tools.write("bin/product_A.resources/page.html", "page")
            let bin = try tools.path("bin")
            tools.answer("/tools/bin/swift sdk configure", Tools.output(0, "sdkRootPath: \(sdk)\nother: x\n"))
            tools.answer(
                "/tools/bin/swift build -c release --swift-sdk swift-6.4.4-RELEASE_static-linux-0.1.0 --triple x86_64-swift-linux-musl --cache-path /cache --show",
                Tools.output(0, "\(bin)\n")
            )
            try builder().build()
            #expect(tools.ran[1].hasPrefix("/tools/bin/swift sdk install https://download.swift.org/"))
            #expect(tools.ran[2].hasSuffix("--product product --force-resolved-versions"))
            #expect(tools.ran.contains("/tools/bin/llvm-objcopy --strip-debug \(bin)/product \(tools.folder)/.build/image/product"))
            #expect(try tools.text(".build/image/swift-backtrace-static") == "backtracer")
            #expect(try tools.text(".build/image/resources/product_A.resources/page.html") == "page")

            tools.answer("/tools/bin/swift sdk list", Tools.output(0, "swift-6.4.4-RELEASE_static-linux-0.1.0\n"))
            tools.state.withLock { $0.ran = [] }
            try builder().clear()
            #expect(try tools.text(".build/image/swift-backtrace-static") == nil)
            try builder().build()
            #expect(!tools.ran.contains { $0.contains("sdk install") })
        }

        @Test
        func `the web client is built for WebAssembly in its own folder, and stands smaller beside the binary`() throws {
            let build = "/tools/bin/swift build -c release --swift-sdk swift-6.4.4-RELEASE_wasm-embedded -Xswiftc -Osize --cache-path /cache"
            try tools.write("product-server/Package.resolved", "the server's pins")
            let server = try tools.path("product-server")
            try tools.write("product-web/Package.resolved", "pins of an earlier release")
            func page() throws(Release.Server.Cause) {
                let client = Release.Server.Page(folder: "../product-web", product: "product-web")
                try Release.Server.Builder.resolve(
                    client: client,
                    swift: "/tools/bin/swift",
                    caching: ["--cache-path", "/cache"],
                    fixed: [],
                    package: server,
                    program: tools.program { _ in }
                )
                try Release.Server.Builder.build(
                    client: client,
                    toolchain: try .static644,
                    swift: "/tools/bin/swift",
                    caching: ["--cache-path", "/cache"],
                    fixed: [],
                    package: server,
                    image: "/work/image",
                    program: tools.program { _ in }
                )
            }
            let resolve = "/tools/bin/swift package --cache-path /cache resolve --force-resolved-versions"
            tools.answer(resolve, Tools.output(1, error: "error: no such commit"))
            #expect(throws: Release.Server.Cause.self) { try page() }
            #expect(!tools.ran.contains { $0.hasPrefix(build) })
            tools.answer(resolve, Tools.output(0))
            tools.answer(build, Tools.output(1, error: "error: no such module"))
            #expect(throws: Release.Server.Cause.self) { try page() }
            tools.answer(build, Tools.output(0, "/bin\n"))
            try page()
            #expect(try tools.text("product-web/Package.resolved") == "the server's pins")
            let opened = tools.ran.firstIndex(of: Release.Server.Builder.opening.joined(separator: " "))
            let built = tools.ran.firstIndex(of: build + " --product product-web")
            let resolved = tools.ran.firstIndex(of: resolve)
            #expect(try #require(opened) < #require(resolved))
            #expect(try #require(resolved) < #require(built))
            let small = tools.ran.first { $0.hasPrefix("wasm-opt ") }
            #expect(small?.hasPrefix("wasm-opt -Oz --strip-debug --strip-producers --strip-target-features --enable-bulk-memory ") == true)
            #expect(small?.hasSuffix(" /bin/product-web.wasm -o /work/image/product-web.wasm") == true)
            #expect(tools.ran.last == small)
        }

        @Test
        func `a client whose packages SwiftPM did not settle on its first pass is built once more, and no other failure is`() {
            for (error, times) in [("error: exhausted attempts to resolve the dependencies graph, with", 2), ("error: no such module", 1)] {
                var ran = 0
                let output = Release.Server.Builder.settled {
                    ran += 1
                    return ran == 1 ? Tools.output(1, error: error) : Tools.output(0, "built")
                }
                #expect(ran == times)
                #expect(output.succeeded == (times == 2))
            }
        }

        @Test
        func `a build that cannot go on says what was missing`() throws {
            let builder = try builder()
            tools.answer("/tools/bin/swift build", Tools.output(0, "/bin\n"))
            func cause() -> Swift.String? {
                do throws(Release.Server.Cause) { try builder.build() } catch { return error.text }
                return nil
            }
            #expect(cause()?.hasPrefix("the SDK swift-6.4.4-RELEASE_static-linux-0.1.0 names no root") == true)
            tools.answer("/tools/bin/swift sdk configure", Tools.output(0, "sdkRootPath: /no/such/sdk\n"))
            #expect(cause()?.hasPrefix("the image's build context") == true)
            tools.answer("/tools/bin/swift build", Tools.output())
            #expect(cause() == "swift build names no folder of its products:\n")
            tools.answer("/tools/bin/swift build", Tools.output(1, error: "/s/A.swift:1:1: error: no member"))
            #expect(cause()?.hasSuffix("error: no member") == true)
            tools.answer("/tools/bin/swift sdk install", Tools.output(1, error: "no such bundle"))
            #expect(cause() == "no such bundle\nexit status 1")
        }

        @Test
        func `the server's tests get their environment in one order, on the pins as they are`() throws {
            try builder().test(environment: [.init("POSTGRES_PORT"): "1", .init("POSTGRES_HOST"): "h"])
            #expect(tools.ran == ["/tools/bin/swift test --cache-path /cache --force-resolved-versions"])
            #expect(
                try Release.Server.Builder.testing("/swift", caching: [], environment: [.init("B"): "2", .init("A"): "1"]) == ["A=1", "B=2", "/swift", "test", "--force-resolved-versions"]
            )
            tools.answer("/tools/bin/swift test", Tools.output(1, error: "error: a test failed"))
            #expect(throws: Release.Server.Cause.self) { try builder().test(environment: [:]) }
        }

        @Test
        func `the tail of a failed test keeps the detail lines under each recorded issue`() {
            let failed = """
                ✘ Test "a price holds" recorded an issue at Price Tests.swift:5:5: Expectation failed: price == 2
                ↳ the price of the plan
                  moved since the last release
                ↳ price == 2 → false
                ↳   price → 1
                ✘ Test "a price holds" failed after 0.001 seconds with 1 issue.
                """
            let passed = Swift.String(repeating: "✔ Test \"another\" passed after 0.001 seconds.\n", count: 30)
            let tail = Release.Server.Builder.tail(Tools.output(1, failed + "\n" + passed))
            #expect(tail.hasSuffix(Swift.String(failed.split(separator: "\n").dropLast().joined(separator: "\n"))))
        }

        @Test
        func `the tail keeps few detail lines of one issue, and says each line once`() {
            let issue = "✘ Test counted() recorded an issue at T.swift:1:1: Expectation failed: rows.isEmpty"
            let details = (1...50).map { "↳ row \($0)" }
            let tail = Release.Server.Builder.tail(Tools.output(1, ([issue] + details).joined(separator: "\n")))
            let lines = tail.split(separator: "\n").map { Swift.String($0) }
            #expect(lines.filter { $0 == issue }.count == 1)
            #expect(lines.filter { $0 == "↳ row 12" }.count == 1)
            #expect(Swift.Set(lines).count == lines.count)
            #expect(lines.count <= 34)
        }

        @Test
        func `a required test runs alone, and passes only when a test of its name ran and none was skipped`() throws {
            let builder = try builder()
            func cause() -> Swift.String? {
                do throws(Release.Server.Cause) { try builder.require(.init("Legal Tests"), environment: [:]) } catch { return error.text }
                return nil
            }
            tools.answer("/tools/bin/swift test", Tools.output(0, "✔ Test \"a skipped row is counted\" passed after 0.001 seconds.\n"))
            #expect(cause() == nil)
            #expect(tools.ran == ["/tools/bin/swift test --cache-path /cache --force-resolved-versions --filter Legal Tests"])
            tools.answer("/tools/bin/swift test", Tools.output(0, error: "warning: No matching test cases were run\n"))
            #expect(cause() == "no test matches the name")
            tools.answer("/tools/bin/swift test", Tools.output(0, "➜ Test \"terms\" skipped: \"off\"\n✔ Test run with 1 test in 1 suite passed.\n"))
            #expect(cause() == "it was skipped:\n➜ Test \"terms\" skipped: \"off\"")
            tools.answer("/tools/bin/swift test", Tools.output(0, "➜ Suite \"Legal\" skipped.\n"))
            #expect(cause()?.hasPrefix("it was skipped") == true)
            tools.answer("/tools/bin/swift test", Tools.output(1, error: "error: a test failed"))
            #expect(cause()?.hasSuffix("error: a test failed") == true)
        }

        @Test
        func `a server with no web client fetches and builds none`() throws {
            let builder = try builder()
            try builder.fetch()
            try builder.page()
            #expect(tools.ran.isEmpty)
        }

        @Test
        func `a resolution that leaves no pin file gives no pins`() throws {
            #expect(try builder().resolve(only: []).isEmpty)
        }

        @Test
        func `a build stops at the program that fails, and names what it said`() throws {
            try tools.write("sdk/usr/libexec/swift/linux-static/swift-backtrace-static", "backtracer")
            tools.answer("/tools/bin/swift build", Tools.output(0, "/bin\n"))
            tools.answer("/tools/bin/swift sdk configure", Tools.output(0, "sdkRootPath: \(tools.folder)/sdk\n"))
            tools.answer("find", Tools.output(1, error: "no copy"))
            #expect(throws: Release.Server.Cause("no copy\nexit status 1")) { try builder().build() }
            try builder().clear()
            tools.answer("mkdir", Tools.output(1, error: "no folder"))
            #expect(throws: Release.Server.Cause("no folder\nexit status 1")) { try builder().build() }
            try builder().clear()
            tools.answer("/tools/bin/llvm-objcopy", Tools.output(1, error: "no binary"))
            #expect(throws: Release.Server.Cause("no binary\nexit status 1")) { try builder().build() }
        }

        @Test
        func `a product whose name is no file name is not built`() throws {
            tools.answer("/tools/bin/swift build", Tools.output(0, "/bin\n"))
            tools.answer("/tools/bin/swift sdk configure", Tools.output(0, "sdkRootPath: /sdk\n"))
            let plain = try Tools.server()
            let server = Release.Server(
                product: "",
                repository: plain.repository,
                image: plain.image,
                health: plain.health,
                toolchain: plain.toolchain,
                platform: plain.platform,
                database: nil
            )
            let builder = Release.Server.Builder.swift(
                server,
                package: tools.folder,
                home: "/home/me",
                swift: "/tools/bin/swift",
                cache: "/cache",
                program: tools.program(),
                log: { _ in }
            )
            let cause = #expect(throws: Release.Server.Cause.self) { try builder.build() }
            #expect(cause?.text.hasPrefix("the product  is no file name") == true)
        }

        @Test
        func `the stripping program is looked for beside swift, or on the search path when swift names no folder`() {
            #expect(Release.Server.Builder.objcopy(beside: "/tools/bin/swift") == "/tools/bin/llvm-objcopy")
            #expect(Release.Server.Builder.objcopy(beside: "swift") == "llvm-objcopy")
        }

        @Test
        func `a program the machine killed is said to have run out of memory`() {
            let tail = Release.Server.Builder.tail(.init(status: .signaled(signal: 9)))
            #expect(tail.hasSuffix(": the process was killed, most often because it ran out of memory"))
        }

        @Test
        func `the detail lines of all issues together stop at forty`() {
            let said = (1...6).flatMap { issue in ["✘ Test t\(issue)() recorded an issue at T.swift:\(issue):1: failed"] + (1...10).map { "↳ \(issue).\($0)" } }
            let lines = Release.Server.Builder.tail(Tools.output(1, (said + (1...20).map { "end \($0)" }).joined(separator: "\n"))).split(separator: "\n")
            #expect(lines.filter { $0.hasPrefix("↳") }.count == 40)
            #expect(lines.last == "✘ Test t6() recorded an issue at T.swift:6:1: failed")
        }

        @Test
        func `an update says each time it leaves the fast way, or waits for the network`() throws {
            tools.answer("git checkout", Tools.output())
            tools.answer("sh -c", Tools.output())
            tools.answer("/tools/bin/swift package", Tools.output(1, error: "error: Could not resolve host: github.com"))
            #expect(throws: Release.Server.Cause.self) { try builder().resolve(only: ["census"]) }
            #expect(
                said.lines.withLock { $0 } == [
                    "SwiftPM did not resolve the packages fetched for it, so it fetches them itself:\nexit status 1\nerror: Could not resolve host: github.com",
                    "the update met a network fault; waiting 30 s, then trying again",
                    "the update met a network fault; waiting 60 s, then trying again",
                    "the update met a network fault; waiting 120 s, then trying again",
                ]
            )
        }

        @Test
        func `a detail line under an issue at the end is said once`() {
            let issue = "✘ Test t() recorded an issue at T.swift:1:1: failed"
            #expect(Release.Server.Builder.tail(Tools.output(1, "before\n\(issue)\n↳ detail\nafter")) == "before\nafter\nexit status 1\n\(issue)\n↳ detail")
        }

        @Test
        func `a required test that is not there does not pass`() throws {
            tools.answer("/tools/bin/swift test", Tools.output(0, "\u{2714} Test \"terms\" passed after 0.001 seconds.\n"))
            tools.answer(
                "/tools/bin/swift test --cache-path /cache --force-resolved-versions --filter No Tests",
                Tools.output(0, error: "warning: No matching test cases were run\n")
            )
            let builder = try builder()
            #expect(try Release.Server.Builder.Laws.proof(builder, .init("Legal Tests"), without: .init("No Tests")))
            let trusting = Release.Server.Builder(answering: Interface.Replaced(builder, Release.Server.Builder.Require.self) { _ throws(Release.Server.Cause) in })
            #expect(try !Release.Server.Builder.Laws.proof(trusting, .init("Legal Tests"), without: .init("No Tests")))
        }

        @Test
        func `an update of one package moves no other`() throws {
            tools.answer("sh -c", Tools.output())
            tools.answer("git checkout", Tools.output())
            let before = Tools.pins(["census": Self.old, "json": Self.old])
            try tools.write("Package.resolved", before)
            let pins = Release.Server.Pin.pins(in: before)
            let builder = try builder { [tools] line in
                guard line.contains(" update") else { return }
                tools.put("Package.resolved", Tools.pins(["census": Self.new, "json": line.hasSuffix(" census") ? Self.old : Self.new]))
            }
            #expect(try Release.Server.Builder.Laws.update(builder, only: "census", from: pins))
            let eager = Release.Server.Builder(
                answering: Interface.Replaced(builder, Release.Server.Builder.Resolve.self) { _ throws(Release.Server.Cause) in try builder.resolve(only: []) }
            )
            #expect(try !Release.Server.Builder.Laws.update(eager, only: "census", from: pins))
        }
    }
#endif
