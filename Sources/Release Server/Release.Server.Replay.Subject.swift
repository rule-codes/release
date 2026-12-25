#if Server
    internal import IETF_RFC_3986

    extension Release.Server.Replay {
        struct Subject: Sendable, Hashable {
            let repository: IETF.RFC.`3986`.URI.Path
            let commit: Git.Object.ID
        }
    }
#endif
