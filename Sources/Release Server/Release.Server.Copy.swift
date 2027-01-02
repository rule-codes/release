#if Server
    extension Release.Server {
        struct Copy: Sendable {
            let backup: Backup

            let scratch: Scratch
        }
    }

    extension Release.Server {
        @concurrent
        func copied(_ machine: Machine) async -> Result<Copy?, Failure> {
            guard database != nil else { return .success(nil) }
            do throws(Failure) { return .success(try copy(machine)) } catch { return .failure(error) }
        }

        func copy(_ machine: Machine) throws(Failure) -> Copy {
            let began = machine.elapsed()
            let backup = try backup(machine)
            let copy = try restored(backup, machine)
            machine.log("time: the backup and its restore took \(Self.time(from: began, to: machine.elapsed()))")
            return copy
        }

        func restored(_ backup: Backup, _ machine: Machine) throws(Failure) -> Copy {
            do throws(Cause) { return .init(backup: backup, scratch: try machine.vault.restore(backup, schemas: database?.schemas ?? [])) } catch {
                throw .unrestored(error.text)
            }
        }

        func renewed(_ copy: Copy, _ machine: Machine) throws(Failure) -> Copy {
            guard machine.now() - copy.backup.made > Backup.life else { return copy }
            machine.log("\(copy.backup.file) became too old during the build, so a new backup is made")
            drop(copy, machine)
            return try self.copy(machine)
        }

        func drop(_ copy: Copy, _ machine: Machine) {
            do throws(Cause) { try machine.vault.drop(copy.scratch) } catch {
                machine.log("the scratch database \(copy.scratch.name.name) was not dropped, and holds a copy of the data:\n\(error.text)")
            }
        }
    }
#endif
