#if Server
    extension Release.Server.Census {
        package enum Kind: Swift.String, Sendable, Equatable {
            case linux
        }
    }

    extension Release.Server.Census.Kind: CustomStringConvertible {
        package var description: Swift.String { rawValue }
    }
#endif
