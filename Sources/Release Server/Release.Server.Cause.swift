#if Server
    extension Release.Server {
        public struct Cause: Swift.Error, Sendable, Hashable {
            public let text: Swift.String

            public init(_ text: Swift.String) {
                self.text = text
            }
        }
    }

    extension Release.Server.Cause {
        static func of<Value, Failure: Swift.Error>(_ what: @autoclosure () -> Swift.String, by make: () throws(Failure) -> Value) throws(Self) -> Value {
            do throws(Failure) { return try make() } catch { throw .init("\(what()): \(error)") }
        }
    }

    extension Release.Server.Cause {
        package static func closed(_ text: Swift.String) -> Swift.String {
            text.split(separator: "\n")
                .filter { line in !["DETAIL:", "CONTEXT:"].contains { line.contains($0) } }
                .joined(separator: "\n")
        }
    }
#endif
