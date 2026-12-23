#if Server
    internal import IETF_RFC_2104

    extension Release.Server.Replay {
        struct Subject: Sendable, Hashable {
            let repository: Swift.String
            let commit: Git.Object.ID
        }
    }
#endif
