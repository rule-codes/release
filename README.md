# release

A release of a product: a server's from its latest main to a healthy deployment, and a release's command line for the executable of the product that releases itself.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/release", branch: "main")`
- `.product(name: "Release", package: "release")`
- `.product(name: "Release Server", package: "release")`
- `.product(name: "Release Docker", package: "release")`
- `.product(name: "Release Clever", package: "release")`
- `.product(name: "Release Command", package: "release")`
- `.product(name: "Release App", package: "release")`
- `.product(name: "Release CoreGraphics", package: "release")`

## Products

- `Release` (library)
- `Release Server` (library)
- `Release Docker` (library)
- `Release Clever` (library)
- `Release Command` (library)
- `Release App` (library)
- `Release CoreGraphics` (library)

## Traits

- `Server`
- `Docker`
- `Clever`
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

### Release_Clever

- `Release.Server.Host.Clever` (struct)
- `Release.Server.Host.Clever.Alias` (typealias)
- `Release.Server.Host.Clever.ID` (typealias)

### Release_Command

- `Release.Server.Command` (struct)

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

- `kept(tree:)`
- `build(_:tree:)`
- `push(_:)`
- `prune(keeping:)`
- `settle(previous:healthy:)`
- `healthy()`

### `Release.Server.Source`

- `prepare()`
- `commit(_:)`
- `place(_:on:)`
- `head(of:)`
- `resolved(at:)`
- `manifest(at:)`
- `record(_:over:)`

### `Release.Server.Web`

- `ask(_:)`
