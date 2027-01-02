#if Server
    public import Release_Server

    extension Release.Server.Host {
        public enum Laws {}
    }

    extension Release.Server.Host.Laws {
        public static func deployments(_ host: Release.Server.Host, _ image: OCI.Distribution.Reference) throws(Release.Server.Cause) -> Swift.Bool {
            var commits: [Release.Server.Deployment.ID: Git.Object.ID] = [:]
            for round in 0..<3 {
                if round > 0 { _ = try host.deploy(image) }
                let listed = try host.deployments()
                guard Swift.Set(listed.map(\.id)).count == listed.count else { return false }
                for deployment in listed {
                    guard commits[deployment.id, default: deployment.commit] == deployment.commit else { return false }
                    commits[deployment.id] = deployment.commit
                }
            }
            return !commits.isEmpty
        }
    }
#endif
