#if Server
    public import Release_Server

    extension Release.Server.Source {
        public enum Laws {}
    }

    extension Release.Server.Source.Laws {
        public static func commit(_ source: Release.Server.Source, pins older: Git.Object.ID) throws(Release.Server.Cause) -> Swift.Bool {
            let head = try source.prepare().head
            let before = source.resolved(at: head)
            try source.place(older)
            let commit = try source.commit("the pins of an older commit").id
            let again = try source.commit("nothing").id
            return before != source.resolved(at: older) && source.resolved(at: commit) == source.resolved(at: older) && source.resolved(at: head) == before
                && again == commit && source.contains(head, in: commit) && !source.contains(commit, in: head)
        }

        public static func join(_ source: Release.Server.Source, pins older: Git.Object.ID) throws(Release.Server.Cause) -> Swift.Bool {
            let head = try source.prepare().head
            var commits: [Git.Object.ID] = []
            for side in ["one side", "the other side"] {
                try source.checkout(head)
                try source.place(older)
                commits.append(try source.commit(side).id)
            }
            guard !source.contains(commits[0], in: commits[1]) else { return false }
            try source.join(commits[0], to: commits[1])
            let joined = try source.commit("both sides").id
            return commits.allSatisfy { source.contains($0, in: joined) && !source.contains(joined, in: $0) }
        }

        public static func record(_ source: Release.Server.Source, pins older: Git.Object.ID) throws(Release.Server.Cause) -> Swift.Bool {
            let head = try source.prepare().head
            try source.place(older)
            let commit = try source.commit("the pins of an older commit").id
            guard commit != head else { return false }
            let first = source.record(commit, over: head)
            let again = source.record(commit, over: head)
            let late = source.record(older, over: head)
            let now = try source.prepare().head
            return first == .recorded && again == .recorded && late == .moved(commit) && now == commit
        }
    }
#endif
