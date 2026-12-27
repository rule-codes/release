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
#endif
