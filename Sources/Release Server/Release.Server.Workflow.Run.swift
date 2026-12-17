#if Server
    public import Interface
    public import Path
    import IETF_RFC_8259

    extension Release.Server {
        public struct Workflow: Sendable, Equatable {
            public let file: Path::Path

            public init(file: Path::Path) {
                self.file = file
            }
        }

        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Gate: Gate.Interface, Sendable {
            public protocol Interface {
                func publish(_ commit: Swift.String, as branch: Swift.String) throws(Release.Server.Cause)

                func run(of workflow: Release.Server.Workflow, at commit: Swift.String) -> Release.Server.Workflow.Run

                func remove(_ branch: Swift.String)
            }
        }
    }

    extension Release.Server.Workflow: ExpressibleByStringLiteral {
        public init(stringLiteral file: Path::Path.StringLiteralType) {
            self.init(file: Path::Path(stringLiteral: file))
        }
    }

    extension Release.Server.Workflow {
        public enum Run: Sendable, Equatable {
            case waiting

            case green(address: Swift.String)

            case red(address: Swift.String)
        }
    }

    extension Release.Server.Workflow.Run {
        package static func listed(_ text: Swift.String) -> Self {
            let value: IETF.RFC.`8259`.Value
            do throws(IETF.RFC.`8259`.Error) {
                value = try IETF.RFC.`8259`.Decode.parse(Swift.Array(text.utf8).map(Byte.init(bitPattern:)))
            } catch {
                return .waiting
            }
            guard let run = value.array?.first, run["status"]?.string == "completed" else { return .waiting }
            let address = run["url"]?.string ?? ""
            return run["conclusion"]?.string == "success" ? .green(address: address) : .red(address: address)
        }
    }
#endif
