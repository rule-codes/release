#if Server
    extension Release.Server {
        func build(_ machine: Machine, resolving: Swift.Bool) async throws(Cause) {
            machine.builder.clear()
            async let server = Self.timed("the Linux build", machine) { () throws(Cause) in try machine.builder.build() }
            async let client = client(machine, resolving: resolving)
            let ended = (server: await server, client: await client)
            try ended.server.get()
            try ended.client.get()
        }

        @concurrent
        private func client(_ machine: Machine, resolving: Swift.Bool) async -> Result<Void, Cause> {
            guard page != nil else { return .success(()) }
            if resolving {
                let resolved = await Self.timed("the web client's resolve", machine) { () throws(Cause) in try machine.builder.fetch() }
                guard case .success = resolved else { return resolved }
            }
            return await Self.timed("the web client's build", machine) { () throws(Cause) in try machine.builder.page() }
        }

        @concurrent
        private static func timed(_ step: Swift.String, _ machine: Machine, _ run: @Sendable () throws(Cause) -> Void) async -> Result<Void, Cause> {
            let began = machine.elapsed()
            do throws(Cause) { try run() } catch { return .failure(error) }
            machine.log("time: \(step) took \(time(from: began, to: machine.elapsed()))")
            return .success(())
        }
    }
#endif
