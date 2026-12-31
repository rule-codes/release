# release

A release of a product: a server's from its latest main to a healthy deployment, and a release's command line for the executable of the product that releases itself.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/release", branch: "main")`
- `.product(name: "Release", package: "release")`
- `.product(name: "Release Server", package: "release")`
- `.product(name: "Release Command", package: "release")`
- `.product(name: "Release App", package: "release")`
- `.product(name: "Release CoreGraphics", package: "release")`

## Products

- `Release` (library)
- `Release Server` (library)
- `Release Command` (library)
- `Release App` (library)
- `Release CoreGraphics` (library)

## Traits

- `Server`
- `Command`
- `App`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Release

- `Release` (enum)

### Release_App

- `Release.App` (struct)
- `Release.App.Archive` (struct)
- `Release.App.Archive.Interface` (protocol)
- `Release.App.Archive.Method` (enum)
- `Release.App.Archive.Request` (struct)
- `Release.App.Build` (struct)
- `Release.App.Build.Kind` (enum)
- `Release.App.Cask` (struct)
- `Release.App.Cask.Entry` (struct)
- `Release.App.Cask.Interface` (protocol)
- `Release.App.Certificate` (enum)
- `Release.App.Check` (struct)
- `Release.App.Check.Facts` (struct)
- `Release.App.Claims` (struct)
- `Release.App.Claims.Claim` (struct)
- `Release.App.Claims.Proof` (struct)
- `Release.App.Claims.Unreadable` (struct)
- `Release.App.Direct` (struct)
- `Release.App.Direct.Run` (struct)
- `Release.App.Direct.Sandbox` (enum)
- `Release.App.Direct.Site` (struct)
- `Release.App.Distribution` (enum)
- `Release.App.Failure` (struct)
- `Release.App.Feed` (struct)
- `Release.App.Feed.Interface` (protocol)
- `Release.App.Feed.Item` (struct)
- `Release.App.Gate` (struct)
- `Release.App.Info` (struct)
- `Release.App.Machine` (struct)
- `Release.App.Notarization` (struct)
- `Release.App.Notarization.Interface` (protocol)
- `Release.App.Project` (struct)
- `Release.App.Project.Interface` (protocol)
- `Release.App.Published` (struct)
- `Release.App.Publisher` (struct)
- `Release.App.Requirements` (struct)
- `Release.App.Rule` (enum)
- `Release.App.Screen` (struct)
- `Release.App.Screen.Interface` (protocol)
- `Release.App.Signing` (struct)
- `Release.App.Signing.Identity` (struct)
- `Release.App.Signing.Interface` (protocol)
- `Release.App.Signing.Keeping` (enum)
- `Release.App.Signing.Signature` (struct)
- `Release.App.Stage` (enum)
- `Release.App.Store` (struct)
- `Release.App.Store.Platform` (enum)
- `Release.App.Store.Run` (struct)
- `Release.App.Unlicensed` (enum)
- `Release.App.Upload` (struct)
- `Release.App.Upload.Interface` (protocol)

### Release_Command

- `Release.Server.Command` (struct)
- `Release.Server.Command.Services` (struct)
- `Release.Server.Command.Workspace` (struct)

### Release_Server

- `Release.Server` (struct)
- `Release.Server.Answer` (struct)
- `Release.Server.Builder` (struct)
- `Release.Server.Builder.Interface` (protocol)
- `Release.Server.Cause` (struct)
- `Release.Server.Check` (struct)
- `Release.Server.Check.Migrations` (enum)
- `Release.Server.Check.Request` (struct)
- `Release.Server.Checkout` (struct)
- `Release.Server.Commit` (struct)
- `Release.Server.Container` (struct)
- `Release.Server.Container.State` (enum)
- `Release.Server.Dependency` (struct)
- `Release.Server.Deployment` (struct)
- `Release.Server.Deployment.ID` (typealias)
- `Release.Server.Deployment.State` (enum)
- `Release.Server.Engine` (struct)
- `Release.Server.Engine.Interface` (protocol)
- `Release.Server.Engine.Name` (struct)
- `Release.Server.Engine.Name.Error` (enum)
- `Release.Server.Failure` (enum)
- `Release.Server.Handover` (struct)
- `Release.Server.Host` (struct)
- `Release.Server.Host.Interface` (protocol)
- `Release.Server.Ledger` (struct)
- `Release.Server.Ledger.Interface` (protocol)
- `Release.Server.Machine` (struct)
- `Release.Server.Mode` (enum)
- `Release.Server.Outcome` (struct)
- `Release.Server.Outcome.Pins` (enum)
- `Release.Server.Pin` (struct)
- `Release.Server.Question` (struct)
- `Release.Server.Question.Route` (enum)
- `Release.Server.Queue` (struct)
- `Release.Server.Queue.Interface` (protocol)
- `Release.Server.Record` (enum)
- `Release.Server.Registry` (struct)
- `Release.Server.Registry.Interface` (protocol)
- `Release.Server.Source` (struct)
- `Release.Server.Source.Interface` (protocol)
- `Release.Server.Ticket` (struct)
- `Release.Server.Ticket.Phase` (enum)
- `Release.Server.Toolchain` (struct)
- `Release.Server.Waits` (enum)
- `Release.Server.Web` (struct)
- `Release.Server.Web.Interface` (protocol)

## Operations

### `Release.App.Archive`

- `build(_:)`
- `export(_:as:to:)`

### `Release.App.Cask`

- `ready()`
- `render(_:)`
- `publish(_:as:)`

### `Release.App.Feed`

- `ready()`
- `builds(in:except:)`
- `previous(in:except:)`
- `offer(_:in:)`
- `signature(update:)`
- `sign(feed:)`
- `upgrade(installed:offered:)`

### `Release.App.Notarization`

- `ready()`
- `notarize(_:)`
- `staple(_:)`

### `Release.App.Project`

- `settings(of:in:)`
- `products(of:in:)`

### `Release.App.Screen`

- `locked()`

### `Release.App.Signing`

- `identities(team:)`
- `sign(_:as:keeping:)`
- `read(_:)`
- `assess(_:)`

### `Release.App.Upload`

- `ready()`
- `send(_:for:)`

### `Release.Server.Builder`

- `resolve(only:)`
- `build()`
- `test(environment:)`

### `Release.Server.Engine`

- `network(_:)`
- `start(_:)`
- `execute(_:in:)`
- `run(_:_:in:platform:)`
- `address(of:port:)`
- `state(of:)`
- `log(of:lines:)`
- `remove(_:network:)`

### `Release.Server.Host`

- `running()`
- `deploy(_:)`
- `deployments()`

### `Release.Server.Ledger`

- `commit(of:)`
- `keep(_:commit:)`

### `Release.Server.Publisher`

- `publish(_:subject:to:)`

### `Release.Server.Queue`

- `take()`
- `others(than:)`
- `move(_:from:to:)`
- `end(_:whole:)`
- `stopped(_:)`
- `give(back:)`

### `Release.Server.Registry`

- `kept(commit:)`
- `build(_:commit:)`
- `push(_:)`
- `prune(keeping:)`
- `settle(previous:healthy:)`
- `healthy()`

### `Release.Server.Source`

- `prepare()`
- `commit(_:)`
- `join(_:to:)`
- `contains(_:in:)`
- `checkout(_:)`
- `place(_:)`
- `head(of:)`
- `resolved(at:)`
- `manifest(at:)`
- `record(_:over:)`

### `Release.Server.Web`

- `ask(_:)`

## Left out

- One order that takes a product to a server and a database of its own. The product's release command, here `release`, moves its schema in steps that a person runs one by one, because pointing the product at its new database lies between them:
  1. `release freeze <add-on> <schema>`: every write to the schema's tables is refused, and reads go on.
  2. `release move <add-on> <schema> to <new add-on> <new schema>`: dumps the frozen schema, proves the dump in a scratch database, restores it in the new database, and compares the two.
  3. Point the product at the new database.
  4. The way back, before step 3: `release thaw <add-on> <schema>`. After it: `release freeze <new add-on> <new schema>`, `release rename <add-on> <schema> to <add-on> <third name>`, `release move <new add-on> <new schema> to <add-on> <schema>`, and point the product at its old database.

  `release copy <add-on> <schema> to <new add-on> <new schema>` copies a schema that goes on taking writes, for a rehearsal.

  `release compare <add-on> <schema> with <new add-on> <new schema>` compares again at any time; it finds a difference as soon as the new schema takes a write.
- What a move does not carry: owners, grants, extensions and large objects. The user of the new database owns the copy. A schema that needs an extension or another schema is refused before anything is written.
