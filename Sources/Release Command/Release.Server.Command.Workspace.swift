#if Command
    public import Path
    public import Process
    public import Release_Server
    import Product_Macro

    extension Release.Server.Command {
        @Memberwise
        public struct Workspace: Sendable {
            public let server: Release.Server

            public let package: Path::Path

            public let deploy: Path::Path

            public let program: Process.Program

            public let write: @Sendable (_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) -> Void

            public let read: @Sendable (_ path: Path::Path) -> Swift.String?
        }
    }
#endif
