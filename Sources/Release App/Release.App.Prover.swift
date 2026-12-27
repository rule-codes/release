#if App
    import Kernel_File
    extension Release.App {
        struct Prover: Sendable {
            let app: Release.App

            let repository: Path::Path

            let machine: Machine
        }
    }

    extension Release.App.Prover {
        func prove() -> Release.App.Claims.Proof {
            do throws(Release.App.Failure) {
                return try proof(in: machine.scratch("claims"))
            } catch {
                return .init(succeeded: false, said: error.description, proven: .zero, failures: [error.description], limits: [])
            }
        }

        private func proof(in parent: Path::Path) throws(Release.App.Failure) -> Release.App.Claims.Proof {
            defer { machine.remove(parent) }
            let text = try machine.read(repository / app.claims)
            let stream = parent / ("claims.jsonl" as Path::Path)
            var run = machine.run(["swift", "test", "--event-stream-output-path", stream.string], in: repository)
            var events = machine.text(stream) ?? ""
            for (index, package) in app.proofs.enumerated() {
                let copy = try Release.App.path("\(parent.string)/proof-\(index)")
                let proof = try Release.App.path("\(parent.string)/proof-\(index).jsonl")
                let checkout = repository / (".build/checkouts" as Path::Path) / package
                let copied = machine.run(["cp", "-c", "-R", checkout.string, copy.string])
                let result = copied.succeeded ? machine.run(["swift", "test", "--event-stream-output-path", proof.string], in: copy) : copied
                events += "\n" + (machine.text(proof) ?? "")
                if run.succeeded { run = result }
            }
            do throws(Release.App.Claims.Unreadable) {
                let claims = try Release.App.Claims(toml: text)
                guard !events.allSatisfy(\.isWhitespace) else { throw .init("swift test reported no tests: \(run.exit) \(run.error)") }
                return .init(
                    succeeded: run.succeeded,
                    said: run.tail,
                    proven: Cardinal(UInt(claims.list.count)),
                    failures: claims.failures(events: events),
                    limits: claims.list.compactMap { claim in claim.limit.map { "\(claim.id): \($0)" } }
                )
            } catch {
                return .init(succeeded: run.succeeded, said: run.tail, proven: .zero, failures: [error.description], limits: [])
            }
        }
    }
#endif
