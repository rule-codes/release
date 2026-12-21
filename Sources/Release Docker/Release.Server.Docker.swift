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
            do {
                return "\(OCI.Distribution.Reference(registry: image.registry, name: image.name, tag: try OCI.Distribution.Tag(tag)))"
            } catch {
                return tag
            }
        }
    }
#endif
