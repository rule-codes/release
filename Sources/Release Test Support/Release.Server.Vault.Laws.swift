#if Server
    public import Release_Server

    extension Release.Server.Vault {
        public enum Laws {}
    }

    extension Release.Server.Vault.Laws {
        public static func newest(
            _ vault: Release.Server.Vault,
            _ schemas: [ISO.`9075`.`2`.Identifier],
            at address: Release.Server.Database.Address
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let backup = try vault.dump(schemas, at: address)
            let newest = try vault.newest()
            let retained = try vault.retained()
            return newest == backup && retained.contains { $0.backup == backup && $0.newest && $0.migrations == nil }
        }

        public static func holding(
            _ vault: Release.Server.Vault,
            _ schemas: [ISO.`9075`.`2`.Identifier],
            at address: Release.Server.Database.Address,
            migrations: [Release.Server.Migration]
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let backup = try vault.dump(schemas, at: address)
            try vault.hold(backup, migrations: migrations)
            return try vault.retained().contains { $0.backup == backup && $0.migrations == migrations }
        }

        public static func restoring(
            _ vault: Release.Server.Vault,
            _ schemas: [ISO.`9075`.`2`.Identifier],
            at address: Release.Server.Database.Address
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let backup = try vault.dump(schemas, at: address)
            var copies: [(migrations: [Release.Server.Migration], objects: [Swift.String])] = []
            for _ in 0..<2 {
                let scratch = try vault.restore(backup, schemas: schemas)
                copies.append((try vault.migrations(in: scratch), try vault.objects(in: scratch)))
                try vault.drop(scratch)
                do throws(Release.Server.Cause) {
                    _ = try vault.objects(in: scratch)
                    return false
                } catch {}
            }
            return copies[0] == copies[1] && !copies[0].objects.isEmpty
        }
    }
#endif
