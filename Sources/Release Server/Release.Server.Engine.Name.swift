#if Server
    extension Release.Server.Engine {
        public struct Name: Sendable, Equatable, Hashable, RawRepresentable {
            public let rawValue: Swift.String

            public init(_ text: some StringProtocol) throws(Error) {
                let text = Swift.String(text)
                guard let first = text.utf8.first, Self.isWord(first), text.utf8.allSatisfy({ Self.isWord($0) || $0 == 95 || $0 == 46 || $0 == 45 }) else {
                    throw .invalid(text)
                }
                self.rawValue = text
            }

            public init?(rawValue: Swift.String) {
                do throws(Error) {
                    try self.init(rawValue)
                } catch {
                    return nil
                }
            }
        }
    }

    extension Release.Server.Engine.Name {
        init(checking text: Swift.String, _ role: Role) {
            let taken = text.map { character in
                character.isASCII && (character.isLetter || character.isNumber || "_.-".contains(character)) ? character : "-"
            }
            self.rawValue = "check-" + Swift.String(taken) + role.rawValue
        }

        private static func isWord(_ byte: UInt8) -> Swift.Bool {
            (97...122).contains(byte) || (65...90).contains(byte) || (48...57).contains(byte)
        }
    }

    extension Release.Server.Engine.Name: CustomStringConvertible {
        public var description: Swift.String { rawValue }
    }
#endif
