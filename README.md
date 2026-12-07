# release

Use this package to release a product from its source to where its users reach it. `Release` is the namespace; each kind of release is a type under it. `Release.Server` is a server's release: from its latest `main`, with the latest `main` of every dependency, to a static Linux binary in an image, checked, pushed by its digest, deployed and healthy. `Release Server` is behind the `Server` trait. `Release Command`, behind the `Command` trait, which turns `Server` on, gives the executable a server releases itself with its command line in one call. The package has no default traits.

## Laws

- A `Release.Server` holds only the product's own facts: the executable, its git remote, the image's name, the deployment folder relative to the home folder, the health address, the Swift toolchain and static Linux SDK it builds with, and the image's platform, the folder of its package inside the repository, empty when the package is the repository's root, and the check of its image as a `Release.Server.Check`. The resolution, the build and the image are that package's; git fetches, checks out and pushes at the clone's root. The machine's places, its home folder, the release clone and the `swift` executable, reach `run(_:)` through its `Release.Server.Driver`, with how it waits and where it logs. The driver starts every command through a `Process.Running` (process' `Process Interface`) and looks at files through a `File.System.Reading` (file-system's `File System Interface`), which cannot change one; it runs each command through `/usr/bin/env`, and a command that cannot start answers with status 127 and the reason.
- A release resolves afresh in its clone, commits the resolution, and pushes that commit to `main` only once the deployment is healthy. When `main` moved since, the outcome says it was not recorded and the next release resolves again.
- A `Release.Server.Check` holds what one server gives for the check of its image: the database's name, the environment variable that gets the database's address, the rest of the environment, the port (given to the image as `PORT`), the health path, and the requests, each with the status expected. The steps are this package's: a Docker network with a throwaway `postgres:18` that trusts every connection and holds that one database, the image started on it with `<variable>=postgres://postgres@<host>:5432/<database>?sslmode=disable` and `PORT=<port>` and published on a free port of `127.0.0.1`, up to 120 tries a second apart for the health path, each request asked with `curl` and its status compared, and the containers and the network removed whatever happened. A request the server does not answer at all counts as status 000.
- The check's steps are tested against stand-ins for Docker and curl. `RELEASE_CHECK_DOCKER=1 swift test --traits Command` also starts a real image beside a real `postgres:18`; it needs a running Docker.
- Nothing is pushed or deployed when the binary, the image or the check fails. Each failure is a case of `Release.Server.Failure` that says what was left behind.
- A release that fails after it deployed is never put back: the new version has already migrated the database. The way back is the backup taken before the release, with the image before it, which the failure names.
- When the deploy command fails, the release asks `clever status` every 10 seconds, up to 60 times, for the commit the deployment folder made, and keeps the deployment if it runs and is healthy.
- Three of the server's images stay on the machine: the one running and two to look back at.
- `Release.Server.Command.main(arguments:_:)` takes a `Release.Server`, refuses any argument but `--help`, and ends the process with 0 when the release is healthy and 1 when it stopped, printing why. Its live driver starts commands with `Process.Running.spawn` and reads files with `File.System.Reading.system`, finds the home folder in the environment and stops when it is not set, waits on the clock it is given (the continuous clock unless a test gives another), keeps the clone in `Library/Caches/<product>` under it, and uses the installed swift.org toolchain of the release's Swift version when there is one, else `/usr/bin/swift`.

## A server that releases itself

The server's repository holds its release values as a library on this package, and an executable that is one call:

```swift
await Release.Server.Command.main(.server)
```

where `Release.Server.server` is the server's own `Release.Server`, declared in that library, which needs only this package's `Release Server` product (trait `Server`). The executable takes the `Release Command` product, and the manifest names this package with the `Command` trait.
