#if Server
    public import Interface

    extension Release.Server {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Vault: Vault.Interface, Sendable {
            public protocol Interface {
                func dump(_ schemas: [ISO.`9075`.`2`.Identifier], at address: Release.Server.Database.Address) throws(Release.Server.Cause) -> Release.Server.Backup

                func newest() throws(Release.Server.Cause) -> Release.Server.Backup?

                func restore(_ backup: Release.Server.Backup, schemas: [ISO.`9075`.`2`.Identifier]) throws(Release.Server.Cause) -> Release.Server.Scratch

                func migrations(in scratch: Release.Server.Scratch) throws(Release.Server.Cause) -> [Release.Server.Migration]

                func objects(in scratch: Release.Server.Scratch) throws(Release.Server.Cause) -> [Swift.String]

                func drop(_ scratch: Release.Server.Scratch) throws(Release.Server.Cause)

                func record(_ proof: Release.Server.Proof) throws(Release.Server.Cause)

                func hold(_ backup: Release.Server.Backup, migrations: [Release.Server.Migration]) throws(Release.Server.Cause)

                func retained() throws(Release.Server.Cause) -> [Release.Server.Backup.Retention]
            }
        }
    }

    extension Release.Server.Vault {
        public static var none: Self {
            let none = Release.Server.Cause("this machine keeps no backups")
            return Self(
                dump: { _ throws(Release.Server.Cause) in throw none },
                newest: { _ throws(Release.Server.Cause) in throw none },
                restore: { _ throws(Release.Server.Cause) in throw none },
                migrations: { _ throws(Release.Server.Cause) in throw none },
                objects: { _ throws(Release.Server.Cause) in throw none },
                drop: { _ throws(Release.Server.Cause) in throw none },
                record: { _ throws(Release.Server.Cause) in throw none },
                hold: { _ throws(Release.Server.Cause) in throw none },
                retained: { _ throws(Release.Server.Cause) in throw none }
            )
        }
    }
#endif
