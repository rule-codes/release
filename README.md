# release

Use this package to release a product from its source to where its users reach it. `Release` is the namespace; each kind of release is a type under it. `Release.Server` is a server's release: from its latest `main` to a static Linux binary in an image, checked, pushed by its digest, deployed and healthy. `Release Server` is behind the `Server` trait. `Release Docker` (trait `Docker`) answers the registry and the container engine with Docker, and `Release Clever` (trait `Clever`) answers the host with a Clever Cloud application; both are here until rule-codes/release#7 decides their own repositories. `Release Command`, behind the `Command` trait, which turns the others on, gives the executable a server releases itself with its command line in one call. The package has no default traits.

## Laws

- A `Release.Server` holds only the product's own facts: the executable, its git remote, the image's name, the health address, the Swift toolchain and static Linux SDK it builds with, the image's platform, the folder of its package inside the repository (empty when the package is the repository's root), the check of its image as a `Release.Server.Check`, the releases it depends on as `Release.Server.Dependency`s, and the requests made of its live address after the deploy.
- `Release.Server.run(_:)` decides; it starts no program and touches no file. Everything outside it is a contract of `Release.Server.Machine`, each an `@Interface`: `Source` (the clone), `Builder` (the Swift toolchain), `Registry` (images), `Engine` (containers for the check), `Web` (HTTP), `Host` (where the image runs) and `Queue` (the releases of one product on one machine), with how it waits, where it logs and how long it has run. A contract that fails throws a `Release.Server.Cause` with what the outside system said, and each failure of the release keeps it.
- A release takes the next numbered ticket of the queue, a file whose name holds its phase: `building`, `handing` while it hands its image to the host, `following` while it follows its deployment, and `stopped` once another one ended it. A phase changes by one rename, so of two who move a ticket at the same moment one fails, and never do two hand an image over at once. A normal release waits while an older ticket belongs to a process that runs. A release that was ended deploys, puts back and records nothing more, and ends with `replaced`, with exit code 0.
- A release that depends on another, such as a writer on its reader, names it in `after`: its git remote and a live address that answers 200 with the commit it runs, in full or abbreviated to at least seven digits. When that address does not name the head of the dependency's `main`, the release ends with `premature` before anything resolves.
- The clone is made exactly the remote's `main`: every local change is discarded, and the log names each discarded path. Ignored files, the build folder among them, stay.
- A release takes the newest of the product's `own` packages over the pins of the last release, and every package once in 24 hours. When one of the two does not resolve or does not compile, it tries the other, once. The failure names the pins that moved.
- Packages are fetched side by side, before SwiftPM resolves them without fetching. SwiftPM alone asks every repository of the graph, one after the other, also when three may move. The release keeps a SwiftPM cache of its own in `Library/Caches/rule-codes-release`: the one of the machine is emptied when it reaches its limit, and then every manifest is compiled again. SwiftPM keeps a manifest per environment, so every program of the release, the command's own update included, runs with the same fixed one.
- The release runs SwiftPM with `SWIFT_DETERMINISTIC_HASHING=1`. Without it, two builds of the same source can give a package different trait flags, and everything above that package is compiled again: a build with nothing changed then takes up to eleven minutes instead of half a minute.
- **A release runs no tests.** They run where a change is made: in the session that pushes it and in CI. What the release itself looks at is whether this image serves.
- An image carries the label `release.tree` with the git tree it was built from, pins included. A release whose tree already has an image on this machine does not build again. The image's build context, `binary`, holds the binary without its debug information but with its symbols, the resources of the build's targets, and the SDK's `swift-backtrace-static`.
- A `Release.Server.Check` holds what one server gives for the check of its image: the database's name, the environment variable that gets the database's address, the rest of the environment, the port (given to the image as `PORT`), the health path, the requests, each with the status expected, and a sitemap whose addresses are asked too. The check starts a throwaway `postgres:18`, lets the image that runs now migrate it, starts the new image over the same database, waits for its health path, asks each request and compares its status, and removes what it started whatever happened. A request with a host goes to `127.0.0.1` with that host in its address. The check never reads the production database.
- The two images over one database also say which migrations the new one adds, and the log names them. When that cannot be known, the log says so as a warning.
- The image is pushed by its digest and handed to the host. When the host starts no deployment of it, the release hands it over once more, and then ends with `unstarted`. A deployment the host stops ends it with `undeployed`; what ran before still runs, and `main` records nothing.
- Once the deployment runs, the health address must answer 200 within 20 asks, 3 seconds apart, and each request the server names in `live` its own status within 5. When one does not, **the release puts back the image that was last healthy**, waits until that one answers, and ends with `unanswered`, which names what answered otherwise. The database is not put back. When nothing was healthy before, or the put-back fails, the failure says so, and `main` records the new pins.
- `main` records the resolution once the live server answers, so that it says what runs. When `main` moved since the fetch, the log says it did not record, and the next release resolves again.
- The last healthy image and the one before it are marked on the machine as `current` and `previous`; three images stay in all.
- After a failure, the last line of the log names the step that failed, and the errors stand directly above it.

## Founder mode

```sh
<server>-release/.build/debug/<server>-release founder
```

**Only Coen orders it. An agent uses it for a release only when Coen asked for that release that way.** It is what merging as an administrator is for a pull request: it does only what puts a working server live. It builds the head of `main` on the pins `main` holds, makes the image, pushes and deploys it, checks the live server, and goes back to the last healthy image by itself when that server does not answer as expected. `founder identity census` also moves the packages it names to their newest.

It ends an older release that is still resolving, building or checking, and waits for one whose image is already on its way to the host. It does not update the command, does not look at the servers this one depends on, does not ask the image its requests, and tries no other pins. The first lines of its output say what it skipped. When the commit holds a migration that the running server has not run, or when that cannot be known, it warns and goes on: going back to the image before does not undo a migration.

## Rollback

```sh
<server>-release/.build/debug/<server>-release rollback
```

It hands the last healthy image that does not run now to the host, at once, also while a release runs: that release is ended. It waits only while another one is handing an image over, which takes seconds. It does not restore the database.

Neither updates the command first, so each runs as it was last built: a normal release or a `dry-run` brings it up to date. Start founder mode and a rollback as the program itself, as above, and without the machine's release lock: `swift run` first builds, and the lock waits for the release that runs.

## The host and the command

- `Release.Server.Host.clever(_:folder:program:write:read:)` keeps its own git repository beside the release clone, links it with `clever link <id>` once, writes `FROM <image>@<digest>` into its Dockerfile, commits, and runs `clever deploy --force --exit-on deploy-start`. It reads the deployments from `clever activity --format json`: `OK` runs, `WIP` is deploying, any other state stopped it.
- `Release.Server.Command.main(_:on:source:)` takes a `Release.Server` and its Clever Cloud application, and ends the process with 0 when the release is healthy or was replaced and 1 when it stopped, printing why. A normal release first updates its own package, three folders above the executable's `main.swift`: when rule-codes/release moved, it builds itself again with only that package moved, or with every package when that does not build, and runs the new build with the same arguments. `founder` and `rollback` never do. Its machine runs git through rule-codes/git, HTTP through rule-codes/http-client's own transport, the queue through file-system, and swift, docker and clever as programs; it keeps the clone in `Library/Caches/<repository>` under the home folder, the deploy repository in `<clone>.deploy` and the queue in `<clone>.releases`, and uses the installed swift.org toolchain of the release's Swift version when there is one, else `/usr/bin/swift`.
- The decision is tested over contract answers made of values. `RELEASE_CHECK_DOCKER=1 swift test --traits Command` also checks a real image beside a real `postgres:18`; it needs a running Docker.

## A server that releases itself

The server's repository holds its release values as a library on this package, and an executable that is one call:

```swift
await Release.Server.Command.main(.server, on: .production)
```

where `Release.Server.server` is the server's own `Release.Server` and `Release.Server.Host.Clever.production` its application, declared in that library, which needs this package's `Release Server` and `Release Clever` products. The executable takes the `Release Command` product, and the manifest names this package with the `Command` trait. The release package keeps no `Package.resolved` in git. A release is

```sh
lockf -k /tmp/swift-release.lock sh -c 'p=<server>-release; swift build --package-path $p || swift package update --package-path $p; swift run --package-path $p'
```

The command updates itself in two places. When its build is sound, `Release.Server.Command.main` updates the package as described above. When the build is not sound, because a dependency of the command was broken at the pins of the local pin file, the executable cannot run to update anything: the `swift build` fails, `swift package update` then resolves the command's own dependencies afresh, and `swift run` builds on the newest heads. Once the broken package is repaired, the same command runs again with no step by hand.
