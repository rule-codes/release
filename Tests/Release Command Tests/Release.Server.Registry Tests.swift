#if Command
    import Process
    import Release_Docker
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Registry Tests` {
        let tools: Tools
        let registry: Release.Server.Registry
        let tree: Git.Object.ID
        let tag: OCI.Distribution.Reference
        let image: OCI.Distribution.Reference

        init() throws {
            tools = Tools()
            registry = .docker(try Tools.server(), package: tools.folder, program: tools.program())
            tree = try Git.Object.ID(Swift.String(repeating: "f1", count: 20))
            tag = try OCI.Distribution.Reference("ghcr.io/owner/product:new")
            image = try OCI.Distribution.Reference("ghcr.io/owner/product@\(Tools.digest)")
        }

        @Test
        func `an image made of a tree is found by its label`() throws {
            #expect(registry.kept(tree: tree) == nil)
            tools.answer("docker images", Tools.output(0, " ghcr.io/owner/product:new \nghcr.io/owner/product:older\n"))
            #expect(registry.kept(tree: tree) == tag)
            #expect(tools.ran.last == "docker images --filter label=release.tree=\(tree) --format {{.Repository}}:{{.Tag}} ghcr.io/owner/product")
        }

        @Test
        func `an image is built for the server's platform and labelled with its tree`() throws {
            try registry.build(tag, tree: tree)
            #expect(
                tools.ran == [
                    "docker build --quiet --platform linux/amd64 --build-context binary=.build/image --label release.tree=\(tree) -t ghcr.io/owner/product:new ."
                ]
            )
            tools.answer("docker build", Tools.output(1, error: "no space"))
            #expect(throws: Release.Server.Cause("no space\nexit status 1")) { try registry.build(tag, tree: tree) }
        }

        @Test
        func `a pushed image is named by the digest the registry gave it`() throws {
            tools.answer("docker inspect", Tools.output(0, "\(image)\n"))
            #expect(try registry.push(tag) == image)
            tools.answer("docker inspect", Tools.output(0, "ghcr.io/owner/product:new\n"))
            #expect(throws: Release.Server.Cause.self) { try registry.push(tag) }
            tools.answer("docker push", Tools.output(1, error: "denied"))
            #expect(throws: Release.Server.Cause("denied\nexit status 1")) { try registry.push(tag) }
        }

        @Test
        func `the newest images and the two marked ones are kept`() {
            tools.answer("docker images", Tools.output(0, "p:4\np:current\np:3\np:previous\np:2\np:1\n"))
            registry.prune(keeping: 2)
            #expect(tools.ran.dropFirst() == ["docker rmi p:2", "docker rmi p:1"])
        }

        @Test
        func `the healthy image and the one before it are marked, and read back by digest`() throws {
            try registry.settle(previous: nil, healthy: image)
            #expect(tools.ran == ["docker tag \(image) ghcr.io/owner/product:current"])
            try registry.settle(previous: image, healthy: image)
            #expect(tools.ran.dropFirst().first == "docker tag \(image) ghcr.io/owner/product:previous")
            tools.answer("docker inspect", Tools.output(1))
            tools.answer("docker inspect --format {{range .RepoDigests}}{{println .}}{{end}} ghcr.io/owner/product:current", Tools.output(0, "\(tag)\n\(image)\n"))
            #expect(registry.healthy() == [image])
            tools.answer("docker tag", Tools.output(1, error: "no such image"))
            #expect(throws: Release.Server.Cause.self) { try registry.settle(previous: nil, healthy: image) }
        }
    }
#endif
