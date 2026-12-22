#if Command
    import Environment
    import Process
    import Release_Docker
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Engine Tests` {
        let tools: Tools
        let engine: Release.Server.Engine
        let name: Release.Server.Engine.Name
        let network: Release.Server.Engine.Name

        init() throws {
            tools = Tools()
            engine = .docker(tools.program())
            name = try .init("check-app")
            network = try .init("check-net")
        }

        @Test
        func `a container starts on its network, published only on this machine`() throws {
            let image = try OCI.Distribution.Reference("ghcr.io/owner/product:new")
            try engine.network(network)
            try engine.start(
                .init(name: name, image: image, network: network, platform: try .init("linux/amd64"), environment: [try .init("B"): "2", try .init("A"): "1"], port: .init(8080))
            )
            try engine.start(.init(name: name, image: image, network: network))
            #expect(
                tools.ran == [
                    "docker network create check-net",
                    "docker run --detach --name check-app --network check-net --platform linux/amd64 --publish 127.0.0.1::8080 --env A=1 --env B=2 ghcr.io/owner/product:new",
                    "docker run --detach --name check-app --network check-net ghcr.io/owner/product:new",
                ]
            )
        }

        @Test
        func `what Docker refuses is thrown with its words`() throws {
            tools.answer("docker", Tools.output(1, error: "refused"))
            let cause = Release.Server.Cause("refused\nexit status 1")
            #expect(throws: cause) { try engine.network(network) }
            #expect(throws: cause) { try engine.execute(["ls"], in: name) }
            #expect(throws: cause) { try engine.start(.init(name: name, image: OCI.Distribution.Reference("ghcr.io/owner/product:new"), network: network)) }
            #expect(engine.address(of: name, port: .init(8080)) == nil)
        }

        @Test
        func `a container's output, address, state and last lines are read`() throws {
            tools.answer("docker exec check-app ls", Tools.output(0, "a\n"))
            #expect(try engine.execute(["ls"], in: name) == "a\n")
            #expect(engine.address(of: name, port: .init(8080)) == nil)
            tools.answer("docker port check-app 8080/tcp", Tools.output(0, "127.0.0.1:49000\n[::1]:49000\n"))
            #expect(engine.address(of: name, port: .init(8080)) == (try .init("127.0.0.1:49000")))
            #expect(engine.state(of: name) == .stopped)
            tools.answer("docker inspect", Tools.output(0, "true\n"))
            #expect(engine.state(of: name) == .running)
            tools.answer("docker logs --tail 5 check-app", Tools.output(0, "last words"))
            #expect(engine.log(of: name, lines: 5).contains("last words"))
        }

        @Test
        func `containers are removed with their volumes, then their network`() {
            engine.remove([name], network: network)
            #expect(tools.ran == ["docker rm --force --volumes check-app", "docker network rm check-net"])
        }

        @Test
        func `a name Docker does not take is no name`() {
            #expect(Release.Server.Engine.Name(rawValue: "check-app") == name)
            #expect(Release.Server.Engine.Name(rawValue: "-app") == nil)
        }
    }
#endif
