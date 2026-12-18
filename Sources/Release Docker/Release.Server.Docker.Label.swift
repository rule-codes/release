#if Docker
    package import Release_Server

    extension Release.Server {
        package enum Docker {
        }
    }

    extension Release.Server.Docker {
        package static let label = "release.tree"

        package static let previous = "previous"

        package static let current = "current"

        package static func named(_ tag: Swift.String, of image: OCI.Distribution.Reference) -> Swift.String {
            // swift-linter:disable:next try optional
            // REASON: the tags above are fixed and valid; an invalid one would only name no image.
            (try? OCI.Distribution.Tag(tag)).map { "\(OCI.Distribution.Reference(registry: image.registry, name: image.name, tag: $0))" } ?? tag
        }
    }
#endif
