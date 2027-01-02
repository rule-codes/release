#if Server
    public import Release_Server

    extension Release.Server.Ledger {
        public enum Laws {}
    }

    extension Release.Server.Ledger.Laws {
        public static func latest(
            _ ledger: Release.Server.Ledger,
            _ image: OCI.Distribution.Reference,
            without absent: OCI.Distribution.Reference,
            _ first: Git.Object.ID,
            then second: Git.Object.ID
        ) throws(Release.Server.Cause) -> Swift.Bool {
            guard first != second, ledger.commit(of: image) == nil else { return false }
            try ledger.keep(image, commit: first)
            let noted = ledger.commit(of: image)
            try ledger.keep(image, commit: second)
            let renoted = ledger.commit(of: image)
            let keeps = noted == first && renoted == second
            let forgets = noted == nil && renoted == nil
            return (keeps || forgets) && ledger.commit(of: absent) == nil
        }
    }
#endif
