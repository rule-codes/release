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
            let text = machine.text(repository / app.claims)
            let parent: Path::Path
            do throws(Release.App.Failure) {
                parent = try machine.scratch("claims")
            } catch {
                return .init(succeeded: false, said: error.description, proven: .zero, failures: [error.description], limits: [])
            }
            defer { machine.remove(parent) }
            let stream = parent / ("claims.jsonl" as Path::Path)
            var run = machine.run(["swift", "test", "--event-stream-output-path", stream.string], in: repository)
            var events = machine.text(stream) ?? ""
            for (index, package) in app.proofs.enumerated() {
                guard let copy = Path::Path(checking: "\(parent.string)/proof-\(index)"),
                    let proof = Path::Path(checking: "\(parent.string)/proof-\(index).jsonl")
                else { continue }
                let checkout = repository / (".build/checkouts" as Path::Path) / package
                let copied = machine.run(["cp", "-c", "-R", checkout.string, copy.string])
                let result = copied.succeeded ? machine.run(["swift", "test", "--event-stream-output-path", proof.string], in: copy) : copied
                events += "\n" + (machine.text(proof) ?? "")
                if run.succeeded { run = result }
            }
            do throws(Release.App.Claims.Unreadable) {
                guard let text else { throw .init("\(app.claims) could not be read") }
                let claims = try Release.App.Claims(toml: text)
                guard !Release.trimmed(events).isEmpty else { throw .init("swift test reported no tests: \(run.exit) \(run.error)") }
                return .init(
                    succeeded: run.succeeded,
                    said: run.tail(),
                    proven: Cardinal(UInt(claims.list.count)),
                    failures: claims.failures(events: events),
                    limits: claims.list.compactMap { claim in claim.limit.map { "\(claim.id): \($0)" } }
                )
            } catch {
                return .init(succeeded: run.succeeded, said: run.tail(), proven: .zero, failures: [error.description], limits: [])
            }
        }
    }
#endif
