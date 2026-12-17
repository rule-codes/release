#if Docker
    package import Release_Server

    extension Release.Server {
        package enum Docker {
        }
    }

    extension Release.Server.Docker {
        package static let label = "release.tree"
    }
#endif
