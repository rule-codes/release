#if Command
    public import Path
    public import Process
    public import Release_Server

    extension Release.Server.Command {
        public struct Workspace: Sendable {
            public let server: Release.Server

            public let package: Path::Path

            public let deploy: Path::Path

            public let program: Process.Program

            public let write: @Sendable (_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) -> Void

            public let read: @Sendable (_ path: Path::Path) -> Swift.String?

            public init(
                server: Release.Server,
                package: Path::Path,
                deploy: Path::Path,
                program: Process.Program,
                write: @escaping @Sendable (_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) -> Void,
                read: @escaping @Sendable (_ path: Path::Path) -> Swift.String?
            ) {
                self.server = server
                self.package = package
                self.deploy = deploy
                self.program = program
                self.write = write
                self.read = read
            }
        }
    }
#endif
