#if App
    public import Plist

    extension Release.App {
        public struct Info: Sendable, Hashable {
            public let plist: Plist

            public init(plist: Plist) {
                self.plist = plist
            }
        }
    }

    extension Release.App.Info {
        public init?(bytes: [Swift.UInt8]) {
            do throws(Plist.Error) {
                self.init(plist: try Plist.parse(bytes))
            } catch {
                return nil
            }
        }

        public subscript(key: Swift.String) -> Swift.String? { Swift.String(plist[key]) }

        public func flag(_ key: Swift.String) -> Swift.Bool { Swift.Bool(plist[key]) == true }
    }
#endif
