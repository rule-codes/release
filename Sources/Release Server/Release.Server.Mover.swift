#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Mover: Mover.Interface, Sendable {
            public protocol Interface {
                func standing(of schema: ISO.`9075`.`2`.Identifier, at address: Release.Server.Database.Address) throws(Release.Server.Cause) -> Release.Server.Standing?

                func freeze(_ schema: ISO.`9075`.`2`.Identifier, at address: Release.Server.Database.Address) throws(Release.Server.Cause)

                func thaw(_ schema: ISO.`9075`.`2`.Identifier, at address: Release.Server.Database.Address) throws(Release.Server.Cause)

                func carry(
                    _ schema: ISO.`9075`.`2`.Identifier,
                    of scratch: Release.Server.Scratch,
                    beside backup: Release.Server.Backup,
                    to address: Release.Server.Database.Address,
                    as name: ISO.`9075`.`2`.Identifier
                ) throws(Release.Server.Cause) -> [Swift.String]

                func rename(
                    _ schema: ISO.`9075`.`2`.Identifier,
                    to name: ISO.`9075`.`2`.Identifier,
                    at address: Release.Server.Database.Address
                ) throws(Release.Server.Cause) -> [Swift.String]

                func contents(of schema: ISO.`9075`.`2`.Identifier, at address: Release.Server.Database.Address) throws(Release.Server.Cause) -> Release.Server.Contents
            }
        }
    }

    extension Release.Server.Mover {
        public static var none: Self {
            let none = Release.Server.Cause("this machine moves no schema")
            return Self(
                standing: { _ throws(Release.Server.Cause) in throw none },
                freeze: { _ throws(Release.Server.Cause) in throw none },
                thaw: { _ throws(Release.Server.Cause) in throw none },
                carry: { _ throws(Release.Server.Cause) in throw none },
                rename: { _ throws(Release.Server.Cause) in throw none },
                contents: { _ throws(Release.Server.Cause) in throw none }
            )
        }
    }
#endif
