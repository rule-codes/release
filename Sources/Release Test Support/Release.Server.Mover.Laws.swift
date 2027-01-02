#if Server
    public import Release_Server

    extension Release.Server.Mover {
        public enum Laws {}
    }

    extension Release.Server.Mover.Laws {
        public static func freezing(
            _ mover: Release.Server.Mover,
            _ schema: ISO.`9075`.`2`.Identifier,
            at address: Release.Server.Database.Address
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let before = try mover.contents(of: schema, at: address)
            guard try mover.standing(of: schema, at: address)?.writable == true else { return false }
            for _ in 0..<2 {
                try mover.freeze(schema, at: address)
                guard try mover.standing(of: schema, at: address)?.refusing == true else { return false }
            }
            let frozen = try mover.contents(of: schema, at: address)
            for _ in 0..<2 {
                try mover.thaw(schema, at: address)
                guard try mover.standing(of: schema, at: address)?.writable == true else { return false }
            }
            let thawed = try mover.contents(of: schema, at: address)
            return frozen == before && thawed == before
        }

        public static func renaming(
            _ mover: Release.Server.Mover,
            _ schema: ISO.`9075`.`2`.Identifier,
            to name: ISO.`9075`.`2`.Identifier,
            at address: Release.Server.Database.Address
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let standing = try mover.standing(of: schema, at: address)
            guard standing != nil, try mover.standing(of: name, at: address) == nil else { return false }
            let before = try mover.contents(of: schema, at: address)
            _ = try mover.rename(schema, to: name, at: address)
            let left = try mover.standing(of: schema, at: address)
            let renamed = try mover.standing(of: name, at: address)
            let after = try mover.contents(of: name, at: address)
            return left == nil && renamed == standing && after == before
        }
    }
#endif
