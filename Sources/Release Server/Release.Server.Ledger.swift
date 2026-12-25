#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Ledger: Ledger.Interface, Sendable {
            public protocol Interface {
                func commit(of image: OCI.Distribution.Reference) -> Git.Object.ID?

                func keep(_ image: OCI.Distribution.Reference, commit: Git.Object.ID) throws(Release.Server.Cause)
            }
        }
    }

    extension Release.Server.Ledger {
        public static var unknown: Self {
            Self(commit: { _ in nil }, keep: { _ throws(Release.Server.Cause) in })
        }
    }
#endif
